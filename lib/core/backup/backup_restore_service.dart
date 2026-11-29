
// ignore_for_file: deprecated_member_use

import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:drift/drift.dart' show Variable, UpdateKind;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../shared/database_instance.dart';
import 'automatic_backup_service.dart';
import 'google_drive_service.dart';

class BackupRestoreService {
  BackupRestoreService._();

  static final BackupRestoreService instance =
      BackupRestoreService._();

  // =====================================
  // INTENTIONAL RESET MARKER
  // =====================================

  Future<File> _getResetMarkerFile() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;

    if (userId == null) {
      throw StateError('No signed-in Firebase account.');
    }

    final directory = await getApplicationDocumentsDirectory();

    return File(
      p.join(
        directory.path,
        'automatic_restore_disabled_$userId.txt',
      ),
    );
  }

  /// Records that the current user intentionally reset
  /// MyMoney on this device.
  Future<void> markIntentionalReset() async {
    final file = await _getResetMarkerFile();

    await file.writeAsString('reset');
  }

  /// Checks whether automatic restore was disabled
  /// by an intentional reset on this device.
  Future<bool> wasIntentionallyReset() async {
    final file = await _getResetMarkerFile();

    return file.exists();
  }

  // =====================================
  // AUTOMATIC RESTORE
  // =====================================

  /// Automatically restores from Google Drive only
  /// when the local database contains no financial data.
  ///
  /// Does not restore automatically after an intentional
  /// reset on this device.
  ///
  /// Returns true if a backup was restored.
  /// Returns false if local data exists, a reset marker
  /// exists, or no cloud backup is available.
  Future<bool> restoreFromGoogleDriveIfLocalDatabaseEmpty() async {
    // Do not automatically restore after the user
    // intentionally reset this account on this device.
    if (await wasIntentionallyReset()) {
      return false;
    }

    final hasExistingData =
        await database.hasExistingFinancialData();

    // Never overwrite existing local financial data.
    if (hasExistingData) {
      return false;
    }

    final backupFile = await GoogleDriveService.instance
        .downloadBackupForAutomaticRestore();

    if (backupFile == null) {
      return false;
    }

    await _restoreFromBackupFile(backupFile);

    // Enable automatic backup after successful restore.
    await AutomaticBackupService.instance
        .enableAutomaticBackup();

    return true;
  }

  // =====================================
  // MANUAL RESTORE
  // =====================================

  /// Manual restore intentionally retains the existing
  /// behavior of replacing local database data.
  Future<void> restoreFromGoogleDrive() async {
    final backupFile =
        await GoogleDriveService.instance.downloadBackup();

    if (backupFile == null) {
      throw Exception('No backup found in Google Drive.');
    }

    await _restoreFromBackupFile(backupFile);
  }

  // =====================================
  // RESTORE BACKUP FILE
  // =====================================

  Future<void> _restoreFromBackupFile(
    File backupFile,
  ) async {
    final userId = DatabaseManager.instance.currentUserId;

    if (userId == null) {
      throw StateError(
        'Cannot restore without an active user.',
      );
    }

    final temporaryDirectory =
        await getTemporaryDirectory();

    final restoreDirectory = Directory(
      p.join(
        temporaryDirectory.path,
        'mymoney_restore',
      ),
    );

    if (await restoreDirectory.exists()) {
      await restoreDirectory.delete(recursive: true);
    }

    await restoreDirectory.create(recursive: true);

    try {
      await extractFileToDisk(
        backupFile.path,
        restoreDirectory.path,
      );

      final snapshotFile = File(
        p.join(
          restoreDirectory.path,
          'my_money.sqlite',
        ),
      );

      if (!await snapshotFile.exists()) {
        throw Exception('Backup database was not found.');
      }

      final appDirectory =
          await getApplicationDocumentsDirectory();

      final sourceImages = Directory(
        p.join(
          restoreDirectory.path,
          'store_images',
        ),
      );

      final destinationImages = Directory(
        p.join(
          appDirectory.path,
          'store_images_$userId',
        ),
      );

      // Replace this user's image folder with the
      // images contained in the selected backup.
      if (await destinationImages.exists()) {
        await destinationImages.delete(recursive: true);
      }

      await destinationImages.create(recursive: true);

      if (await sourceImages.exists()) {
        await for (final entity
            in sourceImages.list(recursive: true)) {
          if (entity is! File) continue;

          final relativePath = p.relative(
            entity.path,
            from: sourceImages.path,
          );

          final destination = File(
            p.join(
              destinationImages.path,
              relativePath,
            ),
          );

          await destination.parent.create(recursive: true);

          await entity.copy(destination.path);
        }
      }

      await database.customStatement(
        'ATTACH DATABASE ? AS backup_db',
        [snapshotFile.path],
      );

      try {
        await database.transaction(() async {
          // =====================================
          // DELETE EXISTING RECORDS
          // Child records must be deleted first.
          // =====================================

          await database.customUpdate(
            'DELETE FROM borrow_lend_payments',
            updates: {database.borrowLendPayments},
            updateKind: UpdateKind.delete,
          );

          await database.customUpdate(
            'DELETE FROM borrow_lends',
            updates: {database.borrowLends},
            updateKind: UpdateKind.delete,
          );

          await database.customUpdate(
            'DELETE FROM transfers',
            updates: {database.transfers},
            updateKind: UpdateKind.delete,
          );

          await database.customUpdate(
            'DELETE FROM due_payments',
            updates: {database.duePayments},
            updateKind: UpdateKind.delete,
          );

          await database.customUpdate(
            'DELETE FROM dues',
            updates: {database.dues},
            updateKind: UpdateKind.delete,
          );

          await database.customUpdate(
            'DELETE FROM transactions',
            updates: {database.transactions},
            updateKind: UpdateKind.delete,
          );

          await database.customUpdate(
            'DELETE FROM categories',
            updates: {database.categories},
            updateKind: UpdateKind.delete,
          );

          await database.customUpdate(
            'DELETE FROM stores',
            updates: {database.stores},
            updateKind: UpdateKind.delete,
          );

          await database.customUpdate(
            'DELETE FROM account_adjustments',
            updates: {database.accountAdjustments},
            updateKind: UpdateKind.delete,
          );

          await database.customUpdate(
            'DELETE FROM accounts',
            updates: {database.accounts},
            updateKind: UpdateKind.delete,
          );

          // =====================================
          // RESTORE SAVED RECORDS
          // Parent records must be restored first.
          // =====================================

          await database.customInsert(
            '''
            INSERT INTO accounts
            SELECT * FROM backup_db.accounts
            ''',
            updates: {database.accounts},
          );

          // Older backups may not contain this table.
          final adjustmentTable =
              await database.customSelect(
            '''
            SELECT name
            FROM backup_db.sqlite_master
            WHERE type = 'table'
              AND name = 'account_adjustments'
            ''',
          ).get();

          if (adjustmentTable.isNotEmpty) {
            await database.customInsert(
              '''
              INSERT INTO account_adjustments
              SELECT * FROM backup_db.account_adjustments
              ''',
              updates: {database.accountAdjustments},
            );
          }

          await database.customInsert(
            '''
            INSERT INTO categories
            SELECT * FROM backup_db.categories
            ''',
            updates: {database.categories},
          );

          await database.customInsert(
            '''
            INSERT INTO stores
            SELECT * FROM backup_db.stores
            ''',
            updates: {database.stores},
          );

          await database.customInsert(
            '''
            INSERT INTO transactions
            SELECT * FROM backup_db.transactions
            ''',
            updates: {database.transactions},
          );

          await database.customInsert(
            '''
            INSERT INTO dues
            SELECT * FROM backup_db.dues
            ''',
            updates: {database.dues},
          );

          await database.customInsert(
            '''
            INSERT INTO due_payments
            SELECT * FROM backup_db.due_payments
            ''',
            updates: {database.duePayments},
          );

          await database.customInsert(
            '''
            INSERT INTO transfers
            SELECT * FROM backup_db.transfers
            ''',
            updates: {database.transfers},
          );

          await database.customInsert(
            '''
            INSERT INTO borrow_lends
            SELECT * FROM backup_db.borrow_lends
            ''',
            updates: {database.borrowLends},
          );

          await database.customInsert(
            '''
            INSERT INTO borrow_lend_payments
            SELECT * FROM backup_db.borrow_lend_payments
            ''',
            updates: {database.borrowLendPayments},
          );

          // =====================================
          // CORRECT STORE IMAGE PATHS
          // Use the active user's image directory.
          // =====================================

          final stores = await database.customSelect(
            '''
            SELECT id, image_path
            FROM stores
            WHERE image_path IS NOT NULL
              AND image_path != ''
            ''',
          ).get();

          for (final store in stores) {
            final oldImagePath =
                store.read<String>('image_path');

            final fileName = p.basename(oldImagePath);

            final newImagePath = p.join(
              destinationImages.path,
              fileName,
            );

            await database.customUpdate(
              '''
              UPDATE stores
              SET image_path = ?
              WHERE id = ?
              ''',
              variables: [
                Variable.withString(newImagePath),
                Variable.withInt(
                  store.read<int>('id'),
                ),
              ],
              updates: {database.stores},
              updateKind: UpdateKind.update,
            );
          }
        });
      } finally {
        await database.customStatement(
          'DETACH DATABASE backup_db',
        );
      }
    } finally {
      if (await restoreDirectory.exists()) {
        await restoreDirectory.delete(recursive: true);
      }
    }
  }
}
