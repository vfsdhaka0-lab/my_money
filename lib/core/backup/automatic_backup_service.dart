
import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../shared/database_instance.dart';
import 'backup_manager.dart';

class AutomaticBackupService {
  AutomaticBackupService._();

  static final AutomaticBackupService instance =
      AutomaticBackupService._();

  Timer? _backupTimer;
  StreamSubscription? _databaseSubscription;

  Future<void>? _backupInProgress;

  bool _isReady = false;
  bool _isPaused = false;

  String? _activeUserId;

  static const Duration _backupDelay =
      Duration(seconds: 5);

  Future<File> _getFile(String name) async {
    final userId = _activeUserId;

    if (userId == null) {
      throw StateError(
        'Automatic backup has no active user.',
      );
    }

    final directory =
        await getApplicationDocumentsDirectory();

    return File(
      p.join(
        directory.path,
        'automatic_backup_${userId}_$name',
      ),
    );
  }

  Future<bool> getAutomaticBackupEnabled() async {
    final file = await _getFile('enabled.txt');
    return file.exists();
  }

  Future<DateTime?> getLastSuccessfulBackupTime() async {
    final file = await _getFile('last_success.txt');

    if (!await file.exists()) return null;

    return DateTime.tryParse(
      await file.readAsString(),
    );
  }

  Future<String?> getLastBackupError() async {
    final file = await _getFile('last_error.txt');

    if (!await file.exists()) return null;

    final error = (await file.readAsString()).trim();

    return error.isEmpty ? null : error;
  }

  Future<void> start() async {
    final userId =
        DatabaseManager.instance.currentUserId;

    if (userId == null) {
      throw StateError(
        'Initialize the user database before starting automatic backup.',
      );
    }

    if (_activeUserId == userId &&
        _databaseSubscription != null) {
      return;
    }

    await stop();

    _activeUserId = userId;
    _isPaused = false;

    final activeDatabase = database;

    _databaseSubscription = activeDatabase
        .tableUpdates(
          TableUpdateQuery.onAllTables(
            activeDatabase.allTables,
          ),
        )
        .listen(
      (_) {
        if (_isReady &&
            !_isPaused &&
            _activeUserId == userId &&
            DatabaseManager.instance.currentUserId == userId) {
          _scheduleBackup();
        }
      },
      onError: (Object error) {},
    );

    await _loadReadiness(userId);
  }

  Future<void> _loadReadiness(String userId) async {
    try {
      final file = await _getFile('enabled.txt');

      if (_activeUserId != userId) return;

      _isReady = await file.exists();

      if (_isReady && !_isPaused) {
        await _checkDailyBackup(userId);
      }
    } catch (_) {
      _isReady = false;
    }
  }

  Future<void> markBackupReady() async {
    final file = await _getFile('enabled.txt');

    await file.writeAsString('enabled');

    _isReady = true;
    _isPaused = false;

    await _recordBackupSuccess();
  }

  Future<void> enableAutomaticBackup() async {
    final file = await _getFile('enabled.txt');

    await file.writeAsString('enabled');

    _isReady = true;
    _isPaused = false;

    _scheduleBackup();
  }

  void _scheduleBackup() {
    if (!_isReady ||
        _isPaused ||
        _activeUserId == null) {
      return;
    }

    _backupTimer?.cancel();

    _backupTimer = Timer(
      _backupDelay,
      () async {
        await _runTrackedBackup();
      },
    );
  }

  Future<void> _runTrackedBackup() async {
    if (!_isReady ||
        _isPaused ||
        _activeUserId == null) {
      return;
    }

    final existing = _backupInProgress;

    if (existing != null) {
      await existing;
      return;
    }

    final operation = _performAutomaticBackup();

    _backupInProgress = operation;

    try {
      await operation;
    } finally {
      if (identical(_backupInProgress, operation)) {
        _backupInProgress = null;
      }
    }
  }

  Future<void> _performAutomaticBackup() async {
    final userId = _activeUserId;

    if (userId == null ||
        _isPaused ||
        DatabaseManager.instance.currentUserId != userId) {
      return;
    }

    try {
      await BackupManager.instance.backupAutomatically();

      if (_activeUserId != userId ||
          _isPaused ||
          DatabaseManager.instance.currentUserId != userId) {
        return;
      }

      await _recordBackupSuccess();
    } catch (error) {
      if (_activeUserId != userId || _isPaused) {
        return;
      }

      try {
        final file = await _getFile('last_error.txt');

        await file.writeAsString(error.toString());
      } catch (_) {}
    }
  }

  Future<void> _checkDailyBackup(String userId) async {
    final lastBackup =
        await getLastSuccessfulBackupTime();

    if (_activeUserId != userId || _isPaused) {
      return;
    }

    final now = DateTime.now();

    final backupIsDue = lastBackup == null ||
        lastBackup.year != now.year ||
        lastBackup.month != now.month ||
        lastBackup.day != now.day;

    if (!backupIsDue) return;

    await _runTrackedBackup();
  }

  Future<void> _recordBackupSuccess() async {
    await _saveSuccessfulBackupTime();
    await _clearBackupError();
  }

  Future<void> _saveSuccessfulBackupTime() async {
    final file = await _getFile('last_success.txt');

    await file.writeAsString(
      DateTime.now().toIso8601String(),
    );
  }

  Future<void> _clearBackupError() async {
    final file = await _getFile('last_error.txt');

    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Pauses automatic backups and waits for any currently
  /// running automatic upload to finish.
  Future<void> pauseAndWait() async {
    _isPaused = true;
    _isReady = false;

    _backupTimer?.cancel();
    _backupTimer = null;

    final runningBackup = _backupInProgress;

    if (runningBackup != null) {
      await runningBackup;
    }
  }

  /// Re-enables automatic backup after a successful reset.
  ///
  /// Does not upload an empty backup immediately.
  /// The next financial database change will schedule
  /// a new automatic backup.
  Future<void> resumeAfterReset() async {
    if (_activeUserId == null) {
      throw StateError(
        'Cannot resume backup without an active user.',
      );
    }

    final file = await _getFile('enabled.txt');

    await file.writeAsString('enabled');

    _isPaused = false;
    _isReady = true;

    // Intentionally do not call _scheduleBackup().
    // The next financial database change will schedule it.
  }

  Future<void> stop() async {
    _isPaused = true;
    _isReady = false;

    _backupTimer?.cancel();
    _backupTimer = null;

    await _databaseSubscription?.cancel();
    _databaseSubscription = null;

    final runningBackup = _backupInProgress;

    if (runningBackup != null) {
      await runningBackup;
    }

    _activeUserId = null;
    _isPaused = false;
  }
}
