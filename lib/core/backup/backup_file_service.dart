
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../shared/database_instance.dart';

class BackupFileService {
  BackupFileService._();

  static final BackupFileService instance =
      BackupFileService._();

  Future<File> createBackupArchive() async {
    final userId = DatabaseManager.instance.currentUserId;

    if (userId == null) {
      throw StateError(
        'Cannot create backup without an active user.',
      );
    }

    final appDirectory =
        await getApplicationDocumentsDirectory();

    final temporaryDirectory =
        await getTemporaryDirectory();

    final snapshotFile = File(
      p.join(
        temporaryDirectory.path,
        'mymoney_database_snapshot.sqlite',
      ),
    );

    final backupFile = File(
      p.join(
        temporaryDirectory.path,
        'mymoney_backup.zip',
      ),
    );

    if (await snapshotFile.exists()) {
      await snapshotFile.delete();
    }

    if (await backupFile.exists()) {
      await backupFile.delete();
    }

    // Create a consistent SQLite database snapshot.
    await database.customStatement(
      'VACUUM INTO ?',
      [snapshotFile.path],
    );

    final encoder = ZipFileEncoder();

    try {
      encoder.create(backupFile.path);

      // Add the database.
      await encoder.addFile(
        snapshotFile,
        'my_money.sqlite',
      );

      // Add only this user's store images.
      // Keep the ZIP folder name as "store_images"
      // so the restore service can find it.
      final imageDirectory = Directory(
        p.join(
          appDirectory.path,
          'store_images_$userId',
        ),
      );

      if (await imageDirectory.exists()) {
        await for (final entity
            in imageDirectory.list(recursive: true)) {
          if (entity is! File) continue;

          final relativePath = p.relative(
            entity.path,
            from: imageDirectory.path,
          );

          await encoder.addFile(
            entity,
            p.posix.join(
              'store_images',
              p.posix.joinAll(p.split(relativePath)),
            ),
          );
        }
      }

      await encoder.close();

      return backupFile;
    } catch (_) {
      await backupFile.delete().catchError((_) => backupFile);
      rethrow;
    } finally {
      if (await snapshotFile.exists()) {
        await snapshotFile.delete();
      }
    }
  }
}
