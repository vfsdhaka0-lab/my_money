import 'package:drift/drift.dart';

class Accounts extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text()();

  // regular or creditCard.
  // Existing accounts remain regular after migration.
  TextColumn get accountType =>
      text().withDefault(const Constant('regular'))();

  // Bank issuing the credit card.
  TextColumn get bankName => text().nullable()();

  // Credit card details. Never store the full card number.
  TextColumn get cardLastFour => text().nullable()();

  TextColumn get clientId => text().nullable()();

  IntColumn get rewardPoints =>
      integer().withDefault(const Constant(0))();

  // Used only for credit card accounts.
  IntColumn get creditLimitPaisa =>
      integer().withDefault(const Constant(0))();

  // Regular account: opening money balance.
  // Credit card: initial outstanding debt.
  IntColumn get openingBalancePaisa =>
      integer().withDefault(const Constant(0))();

  TextColumn get currency =>
      text().withDefault(const Constant('BDT'))();

  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();

  BoolColumn get isActive =>
      boolean().withDefault(const Constant(true))();
}