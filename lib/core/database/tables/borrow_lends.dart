import 'package:drift/drift.dart';

class BorrowLends extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get type => text()();

  TextColumn get personName => text()();

  IntColumn get accountId => integer()();

  IntColumn get amountPaisa => integer()();

  DateTimeColumn get date => dateTime()();

  TextColumn get note => text().nullable()();

  // Whether this record changes the account balance.
  // Existing records default to true during migration.
  BoolColumn get affectsAccountBalance =>
      boolean().withDefault(const Constant(true))();

  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
}