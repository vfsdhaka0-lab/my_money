
import 'backup_file_service.dart';
import 'google_drive_service.dart';

class BackupManager {
  BackupManager._();

  static final BackupManager instance = BackupManager._();

  Future<void>? _backupInProgress;

  bool _isResetting = false;

  Future<void> backupNow() {
    return _runBackup(allowInteraction: true);
  }

  Future<void> backupAutomatically() {
    return _runBackup(allowInteraction: false);
  }

  /// Prevents new backups and waits for any existing
  /// backup upload to finish before resetting data.
  Future<void> beginReset() async {
    _isResetting = true;

    final runningBackup = _backupInProgress;

    if (runningBackup != null) {
      await runningBackup;
    }
  }

  /// Allows backups again after the reset operation ends.
  void endReset() {
    _isResetting = false;
  }

  Future<void> _runBackup({
    required bool allowInteraction,
  }) async {
    if (_isResetting) {
      throw StateError(
        'Backup is temporarily paused while MyMoney data is being reset.',
      );
    }

    final existing = _backupInProgress;

    if (existing != null) {
      await existing;
      return;
    }

    final operation = _createAndUploadBackup(
      allowInteraction: allowInteraction,
    );

    _backupInProgress = operation;

    try {
      await operation;
    } finally {
      if (identical(_backupInProgress, operation)) {
        _backupInProgress = null;
      }
    }
  }

  Future<void> _createAndUploadBackup({
    required bool allowInteraction,
  }) async {
    final backupFile =
        await BackupFileService.instance.createBackupArchive();

    await GoogleDriveService.instance.uploadBackup(
      backupFile,
      allowInteraction: allowInteraction,
    );
  }

  Future<void> downloadBackup() async {
    final backupFile =
        await GoogleDriveService.instance.downloadBackup();

    if (backupFile == null) {
      throw Exception('No backup found in Google Drive.');
    }
  }
}
