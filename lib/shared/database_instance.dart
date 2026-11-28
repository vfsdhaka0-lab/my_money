import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/database/app_database.dart';

class DatabaseManager {
  DatabaseManager._();

  static final DatabaseManager instance = DatabaseManager._();

  AppDatabase? _database;
  String? _currentUserId;

  AppDatabase get database {
    final currentDatabase = _database;

    if (currentDatabase == null) {
      throw StateError(
        'Database has not been initialized for a user.',
      );
    }

    return currentDatabase;
  }

  String? get currentUserId => _currentUserId;

  Future<void> switchUser(String userId) async {
    if (userId.trim().isEmpty) {
      throw ArgumentError('User ID cannot be empty.');
    }

    if (_currentUserId == userId && _database != null) {
      return;
    }

    // Close the previous user's database.
    final previousDatabase = _database;

    _database = null;
    _currentUserId = null;

    if (previousDatabase != null) {
      await previousDatabase.close();
    }

    final directory =
        await getApplicationDocumentsDirectory();

    final databasePath = p.join(
      directory.path,
      'my_money_$userId.sqlite',
    );

    // Open this user's separate database.
    _database = AppDatabase(
      databasePath: databasePath,
    );

    _currentUserId = userId;
  }

  Future<void> closeDatabase() async {
    final currentDatabase = _database;

    _database = null;
    _currentUserId = null;

    if (currentDatabase != null) {
      await currentDatabase.close();
    }
  }
}

// Keep existing database imports working.
AppDatabase get database => DatabaseManager.instance.database;