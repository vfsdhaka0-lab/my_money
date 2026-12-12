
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
  // BACKUP COMPATIBILITY HELPERS
  // =====================================

  Future<bool> _backupHasTable(String tableName) async {
    final result = await database.customSelect(
      '''
      SELECT name
      FROM backup_db.sqlite_master
      WHERE type = 'table'
        AND name = ?
      ''',
      variables: [
        Variable.withString(tableName),
      ],
    ).get();

    return result.isNotEmpty;
  }

  Future<bool> _backupHasColumn(
    String tableName,
    String columnName,
  ) async {
    final result = await database.customSelect(
      'PRAGMA backup_db.table_info($tableName)',
    ).get();

    return result.any(
      (row) => row.read<String>('name') == columnName,
    );
  }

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

  Future<void> markIntentionalReset() async {
    final file = await _getResetMarkerFile();
    await file.writeAsString('reset');
  }

  Future<bool> wasIntentionallyReset() async {
    final file = await _getResetMarkerFile();
    return file.exists();
  }

  // =====================================
  // AUTOMATIC RESTORE
  // =====================================

  Future<bool> restoreFromGoogleDriveIfLocalDatabaseEmpty() async {
    if (await wasIntentionallyReset()) {
      return false;
    }

    final hasExistingData =
        await database.hasExistingFinancialData();

    if (hasExistingData) {
      return false;
    }

    final backupFile = await GoogleDriveService.instance
        .downloadBackupForAutomaticRestore();

    if (backupFile == null) {
      return false;
    }

    await _restoreFromBackupFile(backupFile);

    await AutomaticBackupService.instance
        .enableAutomaticBackup();

    return true;
  }

  // =====================================
  // MANUAL RESTORE
  // =====================================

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

      // Replace this user's image folder.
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
        // Check the backup structure before restoring.
        final hasAccountType =
            await _backupHasColumn('accounts', 'account_type');

        final hasBankName =
            await _backupHasColumn('accounts', 'bank_name');

        final hasCreditLimit =
            await _backupHasColumn(
          'accounts',
          'credit_limit_paisa',
        );

        final hasRelatedTransfer =
            await _backupHasColumn(
          'transactions',
          'related_transfer_id',
        );

        final hasTransferType =
            await _backupHasColumn(
          'transfers',
          'transfer_type',
        );

        final hasCashAdvanceFee =
            await _backupHasColumn(
          'transfers',
          'cash_advance_fee_paisa',
        );

        final hasInterest =
            await _backupHasColumn(
          'transfers',
          'interest_paisa',
        );

        final hasDueDateTable =
            await _backupHasTable('credit_card_due_dates');

        final hasAdjustmentTable =
            await _backupHasTable('account_adjustments');

        await database.transaction(() async {
          // =====================================
          // DELETE EXISTING RECORDS
          // Child records first.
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

          // Delete monthly card dates before accounts.
          await database.customUpdate(
            'DELETE FROM credit_card_due_dates',
            updates: {database.creditCardDueDates},
            updateKind: UpdateKind.delete,
          );

          await database.customUpdate(
            'DELETE FROM accounts',
            updates: {database.accounts},
            updateKind: UpdateKind.delete,
          );

          // =====================================
          // RESTORE ACCOUNTS
          // Supports old version 8 backups.
          // =====================================

          final accountTypeExpression = hasAccountType
              ? 'account_type'
              : "'regular'";

          final bankNameExpression = hasBankName
              ? 'bank_name'
              : 'NULL';

          final creditLimitExpression = hasCreditLimit
              ? 'credit_limit_paisa'
              : '0';

          await database.customInsert(
            '''
            INSERT INTO accounts (
              id,
              name,
              account_type,
              bank_name,
              credit_limit_paisa,
              opening_balance_paisa,
              currency,
              created_at,
              is_active
            )
            SELECT
              id,
              name,
              $accountTypeExpression,
              $bankNameExpression,
              $creditLimitExpression,
              opening_balance_paisa,
              currency,
              created_at,
              is_active
            FROM backup_db.accounts
            ''',
            updates: {database.accounts},
          );

          // =====================================
          // RESTORE ACCOUNT ADJUSTMENTS
          // =====================================

          if (hasAdjustmentTable) {
            await database.customInsert(
              '''
              INSERT INTO account_adjustments
              SELECT * FROM backup_db.account_adjustments
              ''',
              updates: {database.accountAdjustments},
            );
          }

          // =====================================
          // RESTORE CATEGORIES AND STORES
          // =====================================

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

          // =====================================
          // RESTORE TRANSACTIONS
          // Supports old backups without
          // related_transfer_id.
          // =====================================

          final relatedTransferExpression =
              hasRelatedTransfer
                  ? 'related_transfer_id'
                  : 'NULL';

          await database.customInsert(
            '''
            INSERT INTO transactions (
              id,
              account_id,
              category_id,
              related_transfer_id,
              title,
              amount_paisa,
              paid_amount_paisa,
              type,
              note,
              date,
              created_at
            )
            SELECT
              id,
              account_id,
              category_id,
              $relatedTransferExpression,
              title,
              amount_paisa,
              paid_amount_paisa,
              type,
              note,
              date,
              created_at
            FROM backup_db.transactions
            ''',
            updates: {database.transactions},
          );

          // =====================================
          // RESTORE DUES
          // =====================================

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

          // =====================================
          // RESTORE TRANSFERS
          // Supports old backups without
          // credit-card transfer fields.
          // =====================================

          final transferTypeExpression = hasTransferType
              ? 'transfer_type'
              : "'regular'";

          final feeExpression = hasCashAdvanceFee
              ? 'cash_advance_fee_paisa'
              : '0';

          final interestExpression = hasInterest
              ? 'interest_paisa'
              : '0';

          await database.customInsert(
            '''
            INSERT INTO transfers (
              id,
              from_account_id,
              to_account_id,
              transfer_type,
              amount_paisa,
              cash_advance_fee_paisa,
              interest_paisa,
              date,
              note,
              created_at
            )
            SELECT
              id,
              from_account_id,
              to_account_id,
              $transferTypeExpression,
              amount_paisa,
              $feeExpression,
              $interestExpression,
              date,
              note,
              created_at
            FROM backup_db.transfers
            ''',
            updates: {database.transfers},
          );

          // =====================================
          // RESTORE MONTHLY CREDIT CARD DATES
          // Old backups may not contain this table.
          // =====================================

          if (hasDueDateTable) {
            await database.customInsert(
              '''
              INSERT INTO credit_card_due_dates
              SELECT * FROM backup_db.credit_card_due_dates
              ''',
              updates: {database.creditCardDueDates},
            );
          }

          // =====================================
          // RESTORE BORROW & LEND
          // =====================================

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
