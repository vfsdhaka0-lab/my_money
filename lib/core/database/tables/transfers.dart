
import 'package:drift/drift.dart';

class Transfers extends Table {
  IntColumn get id => integer().autoIncrement()();

  // Account money is transferred from.
  IntColumn get fromAccountId => integer()();

  // Account money is transferred to.
  IntColumn get toAccountId => integer()();

  // regular, cashAdvance, or cardBillPayment.
  TextColumn get transferType =>
      text().withDefault(const Constant('regular'))();

  // Transfer amount in paisa.
  IntColumn get amountPaisa => integer()();

  // Optional cash advance fee in paisa.
  IntColumn get cashAdvanceFeePaisa =>
      integer().withDefault(const Constant(0))();

  // Optional interest charged immediately in paisa.
  IntColumn get interestPaisa =>
      integer().withDefault(const Constant(0))();

  DateTimeColumn get date => dateTime()();

  TextColumn get note => text().nullable()();

  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
}
