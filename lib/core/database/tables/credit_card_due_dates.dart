
import 'package:drift/drift.dart';

class CreditCardDueDates extends Table {
  IntColumn get id => integer().autoIncrement()();

  // The credit card account this date belongs to.
  IntColumn get accountId => integer()();

  // The billing month.
  IntColumn get year => integer()();

  IntColumn get month => integer()();

  // Both dates can change every month.
  DateTimeColumn get billingDate => dateTime().nullable()();

  DateTimeColumn get paymentDueDate => dateTime()();

  // Individual reminder settings.
  BoolColumn get remind7DaysBefore =>
      boolean().withDefault(const Constant(true))();

  BoolColumn get remind3DaysBefore =>
      boolean().withDefault(const Constant(true))();

  BoolColumn get remindOnDueDate =>
      boolean().withDefault(const Constant(true))();

  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
}
