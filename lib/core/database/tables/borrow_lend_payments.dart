import 'package:drift/drift.dart';

class BorrowLendPayments extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get borrowLendId => integer()();

  IntColumn get accountId => integer()();

  IntColumn get amountPaisa => integer()();

  DateTimeColumn get date => dateTime()();

  TextColumn get note => text().nullable()();

  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
}