
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import 'tables/accounts.dart';
import 'tables/categories.dart';
import 'tables/transactions.dart';
import 'tables/dues.dart';
import 'tables/due_payments.dart';
import 'tables/stores.dart';
import 'tables/transfers.dart';
import 'tables/borrow_lends.dart';
import 'tables/borrow_lend_payments.dart';
import 'tables/account_adjustments.dart';
import 'tables/credit_card_due_dates.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Accounts,
    Categories,
    Transactions,
    Dues,
    DuePayments,
    Stores,
    Transfers,
    BorrowLends,
    BorrowLendPayments,
    AccountAdjustments,
    CreditCardDueDates,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase({required String databasePath})
      : super(_openConnection(databasePath));

  @override
  int get schemaVersion => 10;

  // =====================================
  // DATABASE MIGRATION
  // =====================================

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(categories, categories.color);
          }

          if (from < 3) {
            await m.addColumn(
              transactions,
              transactions.paidAmountPaisa,
            );

            await m.createTable(dues);
            await m.createTable(duePayments);

            await customStatement(
              'UPDATE transactions '
              'SET paid_amount_paisa = amount_paisa',
            );
          }

          if (from < 4) {
            await m.createTable(stores);
          }

          if (from < 5) {
            await m.createTable(transfers);
          }

          if (from < 6) {
            await m.createTable(borrowLends);
            await m.createTable(borrowLendPayments);
          }

          if (from < 7) {
            await m.createTable(accountAdjustments);
          }

          if (from < 8) {
            await m.addColumn(
              borrowLends,
              borrowLends.affectsAccountBalance,
            );
          }

          if (from < 9) {
            await m.addColumn(
              accounts,
              accounts.accountType,
            );

            await m.addColumn(
              accounts,
              accounts.bankName,
            );

            await m.addColumn(
              accounts,
              accounts.creditLimitPaisa,
            );

            await m.addColumn(
              transactions,
              transactions.relatedTransferId,
            );

            await m.addColumn(
              transfers,
              transfers.transferType,
            );

            await m.addColumn(
              transfers,
              transfers.cashAdvanceFeePaisa,
            );

            await m.addColumn(
              transfers,
              transfers.interestPaisa,
            );

            await m.createTable(creditCardDueDates);
          }

          if (from < 10) {
            await m.addColumn(
              accounts,
              accounts.cardLastFour,
            );

            await m.addColumn(
              accounts,
              accounts.clientId,
            );

            await m.addColumn(
              accounts,
              accounts.rewardPoints,
            );
          }
        },
      );

  // =====================================
  // ACCOUNT BALANCE VALIDATION
  // =====================================

  Future<void> _checkAccountBalance({
    required int accountId,
    required int outgoingAmountPaisa,
  }) async {
    if (outgoingAmountPaisa <= 0) {
      throw ArgumentError(
        'Payment must be greater than zero.',
      );
    }

    final account = await (select(accounts)
          ..where((a) => a.id.equals(accountId)))
        .getSingleOrNull();

    if (account == null) {
      throw StateError('Account not found.');
    }

    if (account.accountType == 'creditCard') {
      throw StateError(
        'Credit cards cannot be used as regular cash accounts.',
      );
    }

    if (account.name.trim().toLowerCase().contains('bank')) {
      return;
    }

    final accountTransactions = await (select(transactions)
          ..where((t) => t.accountId.equals(accountId)))
        .get();

    var currentBalance = account.openingBalancePaisa;

    for (final item in accountTransactions) {
      if (item.type == 'income') {
        currentBalance += item.paidAmountPaisa;
      } else if (item.type == 'expense') {
        currentBalance -= item.paidAmountPaisa;
      }
    }

    final accountPayments = await (select(duePayments)
          ..where((payment) => payment.accountId.equals(accountId)))
        .get();

    for (final payment in accountPayments) {
      currentBalance -= payment.amountPaisa;
    }

    final accountTransfers = await (select(transfers)
          ..where(
            (transfer) =>
                transfer.fromAccountId.equals(accountId) |
                transfer.toAccountId.equals(accountId),
          ))
        .get();

    for (final transfer in accountTransfers) {
      if (transfer.fromAccountId == accountId) {
        currentBalance -= transfer.amountPaisa;
      }

      if (transfer.toAccountId == accountId) {
        currentBalance += transfer.amountPaisa;
      }
    }

    final accountBorrowLends = await (select(borrowLends)
          ..where((item) => item.accountId.equals(accountId)))
        .get();

    for (final item in accountBorrowLends) {
      if (!item.affectsAccountBalance) continue;

      if (item.type == 'borrow') {
        currentBalance += item.amountPaisa;
      } else if (item.type == 'lend') {
        currentBalance -= item.amountPaisa;
      }
    }

    final accountBorrowLendPayments =
        await (select(borrowLendPayments)
              ..where((payment) => payment.accountId.equals(accountId)))
            .get();

    for (final payment in accountBorrowLendPayments) {
      final record = await (select(borrowLends)
            ..where(
              (item) => item.id.equals(payment.borrowLendId),
            ))
          .getSingleOrNull();

      if (record == null) continue;

      if (record.type == 'borrow') {
        currentBalance -= payment.amountPaisa;
      } else if (record.type == 'lend') {
        currentBalance += payment.amountPaisa;
      }
    }

    final accountAdjustmentsList =
        await (select(accountAdjustments)
              ..where(
                (item) => item.accountId.equals(accountId),
              ))
            .get();

    for (final adjustment in accountAdjustmentsList) {
      currentBalance += adjustment.amountPaisa;
    }

    if (currentBalance < outgoingAmountPaisa) {
      throw StateError(
        'Insufficient balance. '
        'Available balance: ${currentBalance / 100} Tk.',
      );
    }
  }

  // =====================================
  // ACCOUNTS
  // =====================================

  Stream<List<Account>> watchAccounts() {
    return select(accounts).watch();
  }

  Stream<List<Account>> watchCreditCards() {
    return (select(accounts)
          ..where((a) => a.accountType.equals('creditCard'))
          ..where((a) => a.isActive.equals(true))
          ..orderBy([
            (a) => OrderingTerm.asc(a.name),
          ]))
        .watch();
  }

  Future<int> addAccount({
    required String name,
    required int openingBalancePaisa,
    String accountType = 'regular',
    String? bankName,
    int creditLimitPaisa = 0,
    String? cardLastFour,
    String? clientId,
    int rewardPoints = 0,
  }) async {
    if (name.trim().isEmpty) {
      throw ArgumentError('Account name cannot be empty.');
    }

    if (openingBalancePaisa < 0) {
      throw ArgumentError(
        'Opening balance cannot be negative.',
      );
    }

    if (accountType != 'regular' &&
        accountType != 'creditCard') {
      throw ArgumentError('Invalid account type.');
    }

    final normalizedLastFour = cardLastFour?.trim();

    if (normalizedLastFour != null &&
        normalizedLastFour.isNotEmpty &&
        !RegExp(r'^\d{4}$').hasMatch(normalizedLastFour)) {
      throw ArgumentError(
        'Enter only the last four digits of the card number.',
      );
    }

    if (rewardPoints < 0) {
      throw ArgumentError(
        'Reward points cannot be negative.',
      );
    }

    if (accountType == 'creditCard') {
      if (bankName == null || bankName.trim().isEmpty) {
        throw ArgumentError(
          'Please enter the credit card issuing bank.',
        );
      }

      if (creditLimitPaisa <= 0) {
        throw ArgumentError(
          'Credit limit must be greater than zero.',
        );
      }

      if (openingBalancePaisa > creditLimitPaisa) {
        throw ArgumentError(
          'Opening outstanding cannot exceed the credit limit.',
        );
      }
    }

    return into(accounts).insert(
      AccountsCompanion.insert(
        name: name.trim(),
        accountType: Value(accountType),
        bankName: Value(bankName?.trim()),
        cardLastFour: Value(
          normalizedLastFour == null ||
                  normalizedLastFour.isEmpty
              ? null
              : normalizedLastFour,
        ),
        clientId: Value(
          clientId == null || clientId.trim().isEmpty
              ? null
              : clientId.trim(),
        ),
        rewardPoints: Value(rewardPoints),
        creditLimitPaisa: Value(creditLimitPaisa),
        openingBalancePaisa: Value(openingBalancePaisa),
      ),
    );
  }

  // EDIT CREDIT CARD DETAILS.
  // Only the last four digits are stored.
  Future<void> updateCreditCardDetails({
    required int accountId,
    String? cardLastFour,
    String? clientId,
    required int rewardPoints,
  }) async {
    final normalizedLastFour = cardLastFour?.trim();

    if (normalizedLastFour != null &&
        normalizedLastFour.isNotEmpty &&
        !RegExp(r'^\d{4}$').hasMatch(normalizedLastFour)) {
      throw ArgumentError(
        'Enter only the last four digits of the card number.',
      );
    }

    if (rewardPoints < 0) {
      throw ArgumentError(
        'Reward points cannot be negative.',
      );
    }

    final account = await (select(accounts)
          ..where((a) => a.id.equals(accountId)))
        .getSingleOrNull();

    if (account == null ||
        account.accountType != 'creditCard') {
      throw StateError(
        'Credit card account not found.',
      );
    }

    final normalizedClientId = clientId?.trim();

    await (update(accounts)
          ..where((a) => a.id.equals(accountId)))
        .write(
      AccountsCompanion(
        cardLastFour: Value(
          normalizedLastFour == null ||
                  normalizedLastFour.isEmpty
              ? null
              : normalizedLastFour,
        ),
        clientId: Value(
          normalizedClientId == null ||
                  normalizedClientId.isEmpty
              ? null
              : normalizedClientId,
        ),
        rewardPoints: Value(rewardPoints),
      ),
    );
  }

  // =====================================
  // CREDIT CARD BALANCE CALCULATIONS
  // =====================================

  Future<int> getCreditCardOutstanding(
    int accountId,
  ) async {
    final account = await (select(accounts)
          ..where((a) => a.id.equals(accountId)))
        .getSingleOrNull();

    if (account == null ||
        account.accountType != 'creditCard') {
      throw StateError('Credit card account not found.');
    }

    var outstanding = account.openingBalancePaisa;

    final cardTransactions = await (select(transactions)
          ..where((t) => t.accountId.equals(accountId)))
        .get();

    for (final item in cardTransactions) {
      if (item.type == 'expense') {
        outstanding += item.amountPaisa;
      } else if (item.type == 'income') {
        outstanding -= item.amountPaisa;
      }
    }

    final cardTransfers = await (select(transfers)
          ..where(
            (t) =>
                t.fromAccountId.equals(accountId) |
                t.toAccountId.equals(accountId),
          ))
        .get();

    for (final item in cardTransfers) {
      if (item.transferType == 'cashAdvance' &&
          item.fromAccountId == accountId) {
        outstanding += item.amountPaisa;
      }

      if (item.transferType == 'cardBillPayment' &&
          item.toAccountId == accountId) {
        outstanding -= item.amountPaisa;
      }
    }

    return outstanding;
  }

  Future<int> getAvailableCredit(int accountId) async {
    final account = await (select(accounts)
          ..where((a) => a.id.equals(accountId)))
        .getSingleOrNull();

    if (account == null ||
        account.accountType != 'creditCard') {
      throw StateError('Credit card account not found.');
    }

    final outstanding =
        await getCreditCardOutstanding(accountId);

    return account.creditLimitPaisa - outstanding;
  }

  // =====================================
  // CREDIT CARD DUE DATE MANAGEMENT
  // =====================================

  Stream<List<CreditCardDueDate>> watchCreditCardDueDates(
    int accountId,
  ) {
    return (select(creditCardDueDates)
          ..where((item) => item.accountId.equals(accountId))
          ..orderBy([
            (item) => OrderingTerm.desc(item.year),
            (item) => OrderingTerm.desc(item.month),
          ]))
        .watch();
  }

  // GET ALL REMINDERS FOR ACTIVE CREDIT CARDS.
  // Used to restore Android notifications after startup
  // and Google Drive backup recovery.
  Future<List<CreditCardDueDateReminder>>
      getActiveCreditCardDueDateReminders() async {
    final query = select(creditCardDueDates).join([
      innerJoin(
        accounts,
        accounts.id.equalsExp(
          creditCardDueDates.accountId,
        ),
      ),
    ]);

    query.where(
      accounts.accountType.equals('creditCard') &
          accounts.isActive.equals(true),
    );

    query.orderBy([
      OrderingTerm.asc(creditCardDueDates.paymentDueDate),
    ]);

    final rows = await query.get();

    return rows.map((row) {
      return CreditCardDueDateReminder(
        dueDate: row.readTable(creditCardDueDates),
        cardName: row.readTable(accounts).name,
      );
    }).toList();
  }

  Future<int> saveCreditCardDueDate({
    required int accountId,
    required int year,
    required int month,
    DateTime? billingDate,
    required DateTime paymentDueDate,
    bool remind7DaysBefore = true,
    bool remind3DaysBefore = true,
    bool remindOnDueDate = true,
  }) async {
    if (year < 2000 || year > 9999) {
      throw ArgumentError('Invalid billing year.');
    }

    if (month < 1 || month > 12) {
      throw ArgumentError('Invalid billing month.');
    }

    return transaction(() async {
      final account = await (select(accounts)
            ..where((a) => a.id.equals(accountId)))
          .getSingleOrNull();

      if (account == null ||
          account.accountType != 'creditCard') {
        throw StateError('Invalid credit card account.');
      }

      final existingRecords = await (select(creditCardDueDates)
            ..where(
              (item) =>
                  item.accountId.equals(accountId) &
                  item.year.equals(year) &
                  item.month.equals(month),
            )
            ..orderBy([
              (item) => OrderingTerm.asc(item.id),
            ])
            ..limit(1))
          .get();

      if (existingRecords.isNotEmpty) {
        final existing = existingRecords.first;

        await (update(creditCardDueDates)
              ..where((item) => item.id.equals(existing.id)))
            .write(
          CreditCardDueDatesCompanion(
            billingDate: Value(billingDate),
            paymentDueDate: Value(paymentDueDate),
            remind7DaysBefore: Value(remind7DaysBefore),
            remind3DaysBefore: Value(remind3DaysBefore),
            remindOnDueDate: Value(remindOnDueDate),
          ),
        );

        return existing.id;
      }

      return into(creditCardDueDates).insert(
        CreditCardDueDatesCompanion.insert(
          accountId: accountId,
          year: year,
          month: month,
          billingDate: Value(billingDate),
          paymentDueDate: paymentDueDate,
          remind7DaysBefore: Value(remind7DaysBefore),
          remind3DaysBefore: Value(remind3DaysBefore),
          remindOnDueDate: Value(remindOnDueDate),
        ),
      );
    });
  }

  Future<void> deleteCreditCardDueDate(int id) async {
    await (delete(creditCardDueDates)
          ..where((item) => item.id.equals(id)))
        .go();
  }

  Future<void> _checkCreditCardLimit({
    required int accountId,
    required int additionalDebtPaisa,
  }) async {
    if (additionalDebtPaisa <= 0) {
      throw ArgumentError(
        'Credit amount must be greater than zero.',
      );
    }

    final available = await getAvailableCredit(accountId);

    if (additionalDebtPaisa > available) {
      throw StateError(
        'Insufficient available credit. '
        'Available credit: ${available / 100} Tk.',
      );
    }
  }

  // CHECK WHETHER THIS INSTALLATION ALREADY HAS DATA.
  Future<bool> hasExistingFinancialData() async {
    final accountsExist =
        await (select(accounts)..limit(1)).getSingleOrNull();

    final categoriesExist =
        await (select(categories)..limit(1)).getSingleOrNull();

    final transactionsExist =
        await (select(transactions)..limit(1)).getSingleOrNull();

    final duesExist =
        await (select(dues)..limit(1)).getSingleOrNull();

    final duePaymentsExist =
        await (select(duePayments)..limit(1)).getSingleOrNull();

    final storesExist =
        await (select(stores)..limit(1)).getSingleOrNull();

    final transfersExist =
        await (select(transfers)..limit(1)).getSingleOrNull();

    final borrowLendsExist =
        await (select(borrowLends)..limit(1)).getSingleOrNull();

    final borrowLendPaymentsExist =
        await (select(borrowLendPayments)..limit(1))
            .getSingleOrNull();

    final adjustmentsExist =
        await (select(accountAdjustments)..limit(1))
            .getSingleOrNull();

    final creditCardDueDatesExist =
        await (select(creditCardDueDates)..limit(1))
            .getSingleOrNull();

    return accountsExist != null ||
        categoriesExist != null ||
        transactionsExist != null ||
        duesExist != null ||
        duePaymentsExist != null ||
        storesExist != null ||
        transfersExist != null ||
        borrowLendsExist != null ||
        borrowLendPaymentsExist != null ||
        adjustmentsExist != null ||
        creditCardDueDatesExist != null;
  }

  // RESET ALL FINANCIAL DATA FOR THE CURRENT USER.
  Future<void> resetAllFinancialData() async {
    await transaction(() async {
      await delete(duePayments).go();
      await delete(borrowLendPayments).go();
      await delete(accountAdjustments).go();
      await delete(creditCardDueDates).go();
      await delete(dues).go();
      await delete(transfers).go();
      await delete(borrowLends).go();
      await delete(transactions).go();
      await delete(stores).go();
      await delete(categories).go();
      await delete(accounts).go();
    });
  }

  // DELETE ACCOUNT ONLY WHEN UNUSED.
  Future<bool> deleteAccountIfUnused(int accountId) async {
    return transaction(() async {
      final linkedTransactions = await (select(transactions)
            ..where((t) => t.accountId.equals(accountId)))
          .get();

      if (linkedTransactions.isNotEmpty) return false;

      final linkedPayments = await (select(duePayments)
            ..where((payment) => payment.accountId.equals(accountId)))
          .get();

      if (linkedPayments.isNotEmpty) return false;

      final linkedTransfers = await (select(transfers)
            ..where(
              (transfer) =>
                  transfer.fromAccountId.equals(accountId) |
                  transfer.toAccountId.equals(accountId),
            ))
          .get();

      if (linkedTransfers.isNotEmpty) return false;

      final linkedBorrowLends = await (select(borrowLends)
            ..where((item) => item.accountId.equals(accountId)))
          .get();

      if (linkedBorrowLends.isNotEmpty) return false;

      final linkedBorrowLendPayments =
          await (select(borrowLendPayments)
                ..where(
                  (payment) => payment.accountId.equals(accountId),
                ))
              .get();

      if (linkedBorrowLendPayments.isNotEmpty) return false;

      final linkedAdjustments = await (select(accountAdjustments)
            ..where((item) => item.accountId.equals(accountId)))
          .get();

      if (linkedAdjustments.isNotEmpty) return false;

      final linkedCreditCardDueDates =
          await (select(creditCardDueDates)
                ..where(
                  (item) => item.accountId.equals(accountId),
                ))
              .get();

      if (linkedCreditCardDueDates.isNotEmpty) return false;

      await (delete(accounts)
            ..where((a) => a.id.equals(accountId)))
          .go();

      return true;
    });
  }

  // =====================================
  // ACCOUNT ADJUSTMENTS
  // =====================================

  Stream<List<AccountAdjustment>> watchAccountAdjustments(
    int accountId,
  ) {
    return (select(accountAdjustments)
          ..where((item) => item.accountId.equals(accountId))
          ..orderBy([
            (item) => OrderingTerm.desc(item.date),
            (item) => OrderingTerm.desc(item.createdAt),
          ]))
        .watch();
  }

  Stream<List<AccountAdjustment>> watchAllAccountAdjustments() {
    return (select(accountAdjustments)
          ..orderBy([
            (item) => OrderingTerm.desc(item.date),
            (item) => OrderingTerm.desc(item.createdAt),
          ]))
        .watch();
  }

  Future<int> addAccountAdjustment({
    required int accountId,
    required int amountPaisa,
    required String reason,
    required DateTime date,
  }) async {
    if (amountPaisa == 0 || reason.trim().isEmpty) {
      throw ArgumentError(
        'Enter a non-zero adjustment and a reason.',
      );
    }

    return transaction(() async {
      final account = await (select(accounts)
            ..where((a) => a.id.equals(accountId)))
          .getSingleOrNull();

      if (account == null) {
        throw StateError('Account not found.');
      }

      if (account.accountType == 'creditCard') {
        throw StateError(
          'Use credit-card transactions to adjust card outstanding.',
        );
      }

      if (amountPaisa < 0) {
        await _checkAccountBalance(
          accountId: accountId,
          outgoingAmountPaisa: -amountPaisa,
        );
      }

      return into(accountAdjustments).insert(
        AccountAdjustmentsCompanion.insert(
          accountId: accountId,
          amountPaisa: amountPaisa,
          reason: reason.trim(),
          date: date,
        ),
      );
    });
  }

  // =====================================
  // CATEGORIES
  // =====================================

  Stream<List<Category>> watchCategories({
    required String type,
  }) {
    final normalizedType = type.trim().toLowerCase();

    return (select(categories)
          ..where(
            (c) => c.type.lower().equals(normalizedType),
          )
          ..where((c) => c.isActive.equals(true))
          ..orderBy([
            (c) => OrderingTerm.asc(c.name),
          ]))
        .watch();
  }

  Future<int> addCategory({
    required String name,
    required String type,
    required String icon,
    required String color,
  }) {
    if (name.trim().isEmpty) {
      throw ArgumentError('Category name cannot be empty.');
    }

    final normalizedType = type.trim().toLowerCase();

    if (normalizedType != 'income' &&
        normalizedType != 'expense') {
      throw ArgumentError('Invalid category type.');
    }

    return into(categories).insert(
      CategoriesCompanion.insert(
        name: name.trim(),
        type: normalizedType,
        icon: Value(icon),
        color: Value(color),
      ),
    );
  }

  Future<void> deleteCategory(int categoryId) async {
    await (update(categories)
          ..where((c) => c.id.equals(categoryId)))
        .write(
      const CategoriesCompanion(
        isActive: Value(false),
      ),
    );
  }

  // =====================================
  // STORES
  // =====================================

  Stream<List<Store>> watchStores() {
    return (select(stores)
          ..orderBy([
            (s) => OrderingTerm.asc(s.name),
          ]))
        .watch();
  }

  Future<int> addStore({
    required String name,
    String? imagePath,
    String? note,
  }) {
    if (name.trim().isEmpty) {
      throw ArgumentError('Store name cannot be empty.');
    }

    return into(stores).insert(
      StoresCompanion.insert(
        name: name.trim(),
        imagePath: Value(imagePath),
        note: Value(note),
      ),
    );
  }

  Future<String?> deleteStore(int storeId) async {
    return transaction(() async {
      final store = await (select(stores)
            ..where((s) => s.id.equals(storeId)))
          .getSingleOrNull();

      if (store == null) return null;

      await (delete(stores)
            ..where((s) => s.id.equals(storeId)))
          .go();

      return store.imagePath;
    });
  }

  // =====================================
  // TRANSACTIONS
  // =====================================

  Stream<List<Transaction>> watchTransactions() {
    return (select(transactions)
          ..orderBy([
            (t) => OrderingTerm.desc(t.date),
          ]))
        .watch();
  }

  Future<int> addTransaction({
    required int accountId,
    required String title,
    required int amountPaisa,
    required String type,
    required DateTime date,
    int? categoryId,
    String? note,
  }) async {
    if (amountPaisa <= 0) {
      throw ArgumentError('Amount must be greater than zero.');
    }

    if (type != 'income' && type != 'expense') {
      throw ArgumentError('Invalid transaction type.');
    }

    return transaction(() async {
      if (type == 'expense') {
        await _checkAccountBalance(
          accountId: accountId,
          outgoingAmountPaisa: amountPaisa,
        );
      } else {
        final account = await (select(accounts)
              ..where((a) => a.id.equals(accountId)))
            .getSingleOrNull();

        if (account == null) {
          throw StateError('Account not found.');
        }

        if (account.accountType == 'creditCard') {
          throw StateError(
            'Use the credit-card purchase or refund operation.',
          );
        }
      }

      return into(transactions).insert(
        TransactionsCompanion.insert(
          accountId: accountId,
          categoryId: Value(categoryId),
          title: title,
          amountPaisa: amountPaisa,
          paidAmountPaisa: Value(amountPaisa),
          type: type,
          date: date,
          note: Value(note),
        ),
      );
    });
  }

  // =====================================
  // CREDIT CARD PURCHASE
  // =====================================

  Future<int> addCreditCardPurchase({
    required int accountId,
    required String title,
    required int amountPaisa,
    required DateTime date,
    int? categoryId,
    String? note,
  }) async {
    if (title.trim().isEmpty || amountPaisa <= 0) {
      throw ArgumentError(
        'Enter a valid purchase title and amount.',
      );
    }

    return transaction(() async {
      final account = await (select(accounts)
            ..where((a) => a.id.equals(accountId)))
          .getSingleOrNull();

      if (account == null ||
          account.accountType != 'creditCard') {
        throw StateError(
          'Please select a valid credit card.',
        );
      }

      await _checkCreditCardLimit(
        accountId: accountId,
        additionalDebtPaisa: amountPaisa,
      );

      return into(transactions).insert(
        TransactionsCompanion.insert(
          accountId: accountId,
          categoryId: Value(categoryId),
          title: title.trim(),
          amountPaisa: amountPaisa,
          paidAmountPaisa: const Value(0),
          type: 'expense',
          date: date,
          note: Value(note),
        ),
      );
    });
  }

  // =====================================
  // CREDIT CARD REFUND
  // =====================================

  Future<int> addCreditCardRefund({
    required int accountId,
    required String title,
    required int amountPaisa,
    required DateTime date,
    int? categoryId,
    String? note,
  }) async {
    if (title.trim().isEmpty || amountPaisa <= 0) {
      throw ArgumentError(
        'Enter a valid refund title and amount.',
      );
    }

    return transaction(() async {
      final account = await (select(accounts)
            ..where((a) => a.id.equals(accountId)))
          .getSingleOrNull();

      if (account == null ||
          account.accountType != 'creditCard') {
        throw StateError('Please select a valid credit card.');
      }

      return into(transactions).insert(
        TransactionsCompanion.insert(
          accountId: accountId,
          categoryId: Value(categoryId),
          title: title.trim(),
          amountPaisa: amountPaisa,
          paidAmountPaisa: const Value(0),
          type: 'income',
          date: date,
          note: Value(note),
        ),
      );
    });
  }

  // =====================================
  // PURCHASE WITH PARTIAL OR FULL DUE
  // =====================================

  Future<int> addPurchaseWithDue({
    required int accountId,
    required String title,
    required int totalAmountPaisa,
    required int paidAmountPaisa,
    required String storeName,
    required DateTime date,
    int? categoryId,
    String? note,
  }) async {
    if (totalAmountPaisa <= 0 ||
        paidAmountPaisa < 0 ||
        paidAmountPaisa > totalAmountPaisa ||
        storeName.trim().isEmpty) {
      throw ArgumentError('Invalid purchase information.');
    }

    return transaction(() async {
      final account = await (select(accounts)
            ..where((a) => a.id.equals(accountId)))
          .getSingleOrNull();

      if (account == null ||
          account.accountType != 'regular') {
        throw StateError(
          'Store purchases with due must use a regular account.',
        );
      }

      if (paidAmountPaisa > 0) {
        await _checkAccountBalance(
          accountId: accountId,
          outgoingAmountPaisa: paidAmountPaisa,
        );
      }

      final transactionId = await into(transactions).insert(
        TransactionsCompanion.insert(
          accountId: accountId,
          categoryId: Value(categoryId),
          title: title,
          amountPaisa: totalAmountPaisa,
          paidAmountPaisa: Value(paidAmountPaisa),
          type: 'expense',
          date: date,
          note: Value(note),
        ),
      );

      if (paidAmountPaisa < totalAmountPaisa) {
        await into(dues).insert(
          DuesCompanion.insert(
            storeName: storeName.trim(),
            transactionId: transactionId,
            initialPaidPaisa: paidAmountPaisa,
            note: Value(note),
          ),
        );
      }

      return transactionId;
    });
  }

  // DELETE TRANSACTION AND RELATED DUE RECORDS.
  Future<void> deleteTransaction(int transactionId) async {
    await transaction(() async {
      final item = await (select(transactions)
            ..where((t) => t.id.equals(transactionId)))
          .getSingleOrNull();

      if (item == null) return;

      if (item.relatedTransferId != null) {
        throw StateError(
          'This charge belongs to a cash advance transfer. '
          'Delete the related transfer instead.',
        );
      }

      final relatedDues = await (select(dues)
            ..where((d) => d.transactionId.equals(transactionId)))
          .get();

      for (final due in relatedDues) {
        await (delete(duePayments)
              ..where((payment) => payment.dueId.equals(due.id)))
            .go();
      }

      await (delete(dues)
            ..where((d) => d.transactionId.equals(transactionId)))
          .go();

      await (delete(transactions)
            ..where((t) => t.id.equals(transactionId)))
          .go();
    });
  }

  // =====================================
  // TRANSFERS
  // =====================================

  Stream<List<Transfer>> watchTransfers() {
    return (select(transfers)
          ..orderBy([
            (t) => OrderingTerm.desc(t.date),
            (t) => OrderingTerm.desc(t.createdAt),
          ]))
        .watch();
  }

  Future<int> addTransfer({
    required int fromAccountId,
    required int toAccountId,
    required int amountPaisa,
    required DateTime date,
    String? note,
  }) async {
    if (fromAccountId == toAccountId) {
      throw ArgumentError(
        'Please select two different accounts.',
      );
    }

    if (amountPaisa <= 0) {
      throw ArgumentError(
        'Transfer amount must be greater than zero.',
      );
    }

    return transaction(() async {
      await _checkAccountBalance(
        accountId: fromAccountId,
        outgoingAmountPaisa: amountPaisa,
      );

      final destinationAccount =
          await (select(accounts)
                ..where((a) => a.id.equals(toAccountId)))
              .getSingleOrNull();

      if (destinationAccount == null ||
          destinationAccount.accountType != 'regular') {
        throw StateError(
          'Regular transfers must use regular accounts.',
        );
      }

      return into(transfers).insert(
        TransfersCompanion.insert(
          fromAccountId: fromAccountId,
          toAccountId: toAccountId,
          amountPaisa: amountPaisa,
          date: date,
          note: Value(note),
        ),
      );
    });
  }

  // =====================================
  // CREDIT CARD CASH ADVANCE
  // =====================================

  Future<int> addCreditCardCashAdvance({
    required int cardAccountId,
    required int destinationAccountId,
    required int amountPaisa,
    required int cashAdvanceFeePaisa,
    required int interestPaisa,
    required DateTime date,
    String? note,
  }) async {
    if (amountPaisa <= 0 ||
        cashAdvanceFeePaisa < 0 ||
        interestPaisa < 0) {
      throw ArgumentError(
        'Invalid cash advance amounts.',
      );
    }

    if (cardAccountId == destinationAccountId) {
      throw ArgumentError(
        'Source and destination accounts must be different.',
      );
    }

    return transaction(() async {
      final card = await (select(accounts)
            ..where((a) => a.id.equals(cardAccountId)))
          .getSingleOrNull();

      final destination = await (select(accounts)
            ..where((a) => a.id.equals(destinationAccountId)))
          .getSingleOrNull();

      if (card == null ||
          card.accountType != 'creditCard') {
        throw StateError('Invalid credit card.');
      }

      if (destination == null ||
          destination.accountType != 'regular') {
        throw StateError(
          'Select a regular Cash, bKash, or Bank account.',
        );
      }

      final totalCharges =
          cashAdvanceFeePaisa + interestPaisa;

      final totalCardDebt =
          amountPaisa + totalCharges;

      await _checkCreditCardLimit(
        accountId: cardAccountId,
        additionalDebtPaisa: totalCardDebt,
      );

      final transferId = await into(transfers).insert(
        TransfersCompanion.insert(
          fromAccountId: cardAccountId,
          toAccountId: destinationAccountId,
          transferType: const Value('cashAdvance'),
          amountPaisa: amountPaisa,
          cashAdvanceFeePaisa: Value(cashAdvanceFeePaisa),
          interestPaisa: Value(interestPaisa),
          date: date,
          note: Value(note),
        ),
      );

      // One automatic expense transaction for fee + interest.
      if (totalCharges > 0) {
        final existingCategories = await (select(categories)
              ..where(
                (c) =>
                    c.name.lower().equals('credit card charges') &
                    c.type.lower().equals('expense'),
              )
              ..orderBy([
                (c) => OrderingTerm.asc(c.id),
              ]))
            .get();

        int categoryId;

        if (existingCategories.isNotEmpty) {
          final existingCategory = existingCategories.first;
          categoryId = existingCategory.id;

          if (!existingCategory.isActive) {
            await (update(categories)
                  ..where(
                    (c) => c.id.equals(existingCategory.id),
                  ))
                .write(
              const CategoriesCompanion(
                isActive: Value(true),
              ),
            );
          }
        } else {
          categoryId = await into(categories).insert(
            CategoriesCompanion.insert(
              name: 'Credit Card Charges',
              type: 'expense',
              icon: const Value('credit_card'),
              color: const Value('#4FA38D'),
            ),
          );
        }

        await into(transactions).insert(
          TransactionsCompanion.insert(
            accountId: cardAccountId,
            categoryId: Value(categoryId),
            relatedTransferId: Value(transferId),
            title: 'Fund Transfer Fee',
            amountPaisa: totalCharges,
            paidAmountPaisa: const Value(0),
            type: 'expense',
            date: date,
            note: Value(
              'Cash advance fee: ${cashAdvanceFeePaisa / 100} Tk. '
              'Interest: ${interestPaisa / 100} Tk. '
              'Transfer #$transferId',
            ),
          ),
        );
      }

      return transferId;
    });
  }

  // =====================================
  // CREDIT CARD BILL PAYMENT
  // =====================================

  Future<int> addCreditCardBillPayment({
    required int sourceAccountId,
    required int cardAccountId,
    required int amountPaisa,
    required DateTime date,
    String? note,
  }) async {
    if (amountPaisa <= 0) {
      throw ArgumentError(
        'Bill payment must be greater than zero.',
      );
    }

    if (sourceAccountId == cardAccountId) {
      throw ArgumentError(
        'Select two different accounts.',
      );
    }

    return transaction(() async {
      final card = await (select(accounts)
            ..where((a) => a.id.equals(cardAccountId)))
          .getSingleOrNull();

      final source = await (select(accounts)
            ..where((a) => a.id.equals(sourceAccountId)))
          .getSingleOrNull();

      if (card == null ||
          card.accountType != 'creditCard') {
        throw StateError('Invalid credit card.');
      }

      if (source == null ||
          source.accountType != 'regular') {
        throw StateError(
          'Select a regular account for bill payment.',
        );
      }

      final outstanding =
          await getCreditCardOutstanding(cardAccountId);

      if (outstanding <= 0 || amountPaisa > outstanding) {
        throw StateError(
          'Payment exceeds the outstanding card balance. '
          'Outstanding: ${outstanding / 100} Tk.',
        );
      }

      await _checkAccountBalance(
        accountId: sourceAccountId,
        outgoingAmountPaisa: amountPaisa,
      );

      return into(transfers).insert(
        TransfersCompanion.insert(
          fromAccountId: sourceAccountId,
          toAccountId: cardAccountId,
          transferType: const Value('cardBillPayment'),
          amountPaisa: amountPaisa,
          date: date,
          note: Value(note),
        ),
      );
    });
  }

  // =====================================
  // BORROW & LEND
  // =====================================

  Stream<List<BorrowLend>> watchBorrowLends() {
    return (select(borrowLends)
          ..orderBy([
            (item) => OrderingTerm.desc(item.date),
            (item) => OrderingTerm.desc(item.createdAt),
          ]))
        .watch();
  }

  Stream<List<BorrowLendPayment>> watchBorrowLendPayments(
    int borrowLendId,
  ) {
    return (select(borrowLendPayments)
          ..where(
            (payment) =>
                payment.borrowLendId.equals(borrowLendId),
          )
          ..orderBy([
            (payment) => OrderingTerm.desc(payment.date),
          ]))
        .watch();
  }

  Stream<List<BorrowLendPayment>> watchAllBorrowLendPayments() {
    return (select(borrowLendPayments)
          ..orderBy([
            (payment) => OrderingTerm.desc(payment.date),
          ]))
        .watch();
  }

  Future<int> addBorrowLend({
    required String type,
    required String personName,
    required int accountId,
    required int amountPaisa,
    required DateTime date,
    bool affectsAccountBalance = true,
    String? note,
  }) async {
    if (type != 'borrow' && type != 'lend') {
      throw ArgumentError('Invalid borrow/lend type.');
    }

    if (personName.trim().isEmpty || amountPaisa <= 0) {
      throw ArgumentError(
        'Invalid borrow/lend information.',
      );
    }

    return transaction(() async {
      final account = await (select(accounts)
            ..where((a) => a.id.equals(accountId)))
          .getSingleOrNull();

      if (account == null ||
          account.accountType != 'regular') {
        throw StateError(
          'Borrow and lend records must use regular accounts.',
        );
      }

      if (type == 'lend' && affectsAccountBalance) {
        await _checkAccountBalance(
          accountId: accountId,
          outgoingAmountPaisa: amountPaisa,
        );
      }

      return into(borrowLends).insert(
        BorrowLendsCompanion.insert(
          type: type,
          personName: personName.trim(),
          accountId: accountId,
          amountPaisa: amountPaisa,
          date: date,
          affectsAccountBalance: Value(affectsAccountBalance),
          note: Value(note),
        ),
      );
    });
  }

  Future<int> getOutstandingBorrowLend(
    int borrowLendId,
  ) async {
    final record = await (select(borrowLends)
          ..where((item) => item.id.equals(borrowLendId)))
        .getSingleOrNull();

    if (record == null) {
      throw StateError('Borrow/lend record not found.');
    }

    final payments = await (select(borrowLendPayments)
          ..where(
            (payment) =>
                payment.borrowLendId.equals(borrowLendId),
          ))
        .get();

    final totalPaid = payments.fold<int>(
      0,
      (total, payment) => total + payment.amountPaisa,
    );

    return record.amountPaisa - totalPaid;
  }

  Future<void> addBorrowLendPayment({
    required int borrowLendId,
    required int accountId,
    required int amountPaisa,
    required DateTime date,
    String? note,
  }) async {
    if (amountPaisa <= 0) {
      throw ArgumentError(
        'Payment must be greater than zero.',
      );
    }

    await transaction(() async {
      final record = await (select(borrowLends)
            ..where((item) => item.id.equals(borrowLendId)))
          .getSingleOrNull();

      if (record == null) {
        throw StateError('Borrow/lend record not found.');
      }

      final outstanding =
          await getOutstandingBorrowLend(borrowLendId);

      if (outstanding <= 0 || amountPaisa > outstanding) {
        throw StateError(
          'Payment exceeds the outstanding amount.',
        );
      }

      final account = await (select(accounts)
            ..where((a) => a.id.equals(accountId)))
          .getSingleOrNull();

      if (account == null ||
          account.accountType != 'regular') {
        throw StateError(
          'Repayments must use a regular account.',
        );
      }

      if (record.type == 'borrow') {
        await _checkAccountBalance(
          accountId: accountId,
          outgoingAmountPaisa: amountPaisa,
        );
      }

      await into(borrowLendPayments).insert(
        BorrowLendPaymentsCompanion.insert(
          borrowLendId: borrowLendId,
          accountId: accountId,
          amountPaisa: amountPaisa,
          date: date,
          note: Value(note),
        ),
      );
    });
  }

  Future<bool> deleteCompletedBorrowLend(
    int borrowLendId,
  ) async {
    return transaction(() async {
      final record = await (select(borrowLends)
            ..where((item) => item.id.equals(borrowLendId)))
          .getSingleOrNull();

      if (record == null) return false;

      final payments = await (select(borrowLendPayments)
            ..where(
              (payment) =>
                  payment.borrowLendId.equals(borrowLendId),
            ))
          .get();

      final totalPaid = payments.fold<int>(
        0,
        (total, payment) => total + payment.amountPaisa,
      );

      if (totalPaid != record.amountPaisa) return false;

      final adjustments = <int, int>{};

      void addAdjustment(int accountId, int amount) {
        adjustments[accountId] =
            (adjustments[accountId] ?? 0) + amount;
      }

      if (record.affectsAccountBalance) {
        if (record.type == 'borrow') {
          addAdjustment(
            record.accountId,
            record.amountPaisa,
          );
        } else if (record.type == 'lend') {
          addAdjustment(
            record.accountId,
            -record.amountPaisa,
          );
        } else {
          throw StateError(
            'Invalid borrow/lend record type.',
          );
        }
      } else if (record.type != 'borrow' &&
          record.type != 'lend') {
        throw StateError(
          'Invalid borrow/lend record type.',
        );
      }

      for (final payment in payments) {
        if (record.type == 'borrow') {
          addAdjustment(
            payment.accountId,
            -payment.amountPaisa,
          );
        } else {
          addAdjustment(
            payment.accountId,
            payment.amountPaisa,
          );
        }
      }

      for (final entry in adjustments.entries) {
        if (entry.value == 0) continue;

        final account = await (select(accounts)
              ..where((a) => a.id.equals(entry.key)))
            .getSingleOrNull();

        if (account == null) {
          throw StateError(
            'An affected account was not found.',
          );
        }

        await (update(accounts)
              ..where((a) => a.id.equals(entry.key)))
            .write(
          AccountsCompanion(
            openingBalancePaisa: Value(
              account.openingBalancePaisa + entry.value,
            ),
          ),
        );
      }

      await (delete(borrowLendPayments)
            ..where(
              (payment) =>
                  payment.borrowLendId.equals(borrowLendId),
            ))
          .go();

      await (delete(borrowLends)
            ..where((item) => item.id.equals(borrowLendId)))
          .go();

      return true;
    });
  }

  // =====================================
  // DUES
  // =====================================

  Stream<List<Due>> watchDues() {
    return (select(dues)
          ..orderBy([
            (d) => OrderingTerm.desc(d.createdAt),
          ]))
        .watch();
  }

  Future<int> getOutstandingDue(int dueId) async {
    final due = await (select(dues)
          ..where((d) => d.id.equals(dueId)))
        .getSingleOrNull();

    if (due == null) {
      throw StateError('Due record not found.');
    }

    final purchase = await (select(transactions)
          ..where((t) => t.id.equals(due.transactionId)))
        .getSingleOrNull();

    if (purchase == null) {
      throw StateError('Purchase transaction not found.');
    }

    final payments = await (select(duePayments)
          ..where((payment) => payment.dueId.equals(dueId)))
        .get();

    final totalPayments = payments.fold<int>(
      0,
      (total, payment) => total + payment.amountPaisa,
    );

    return purchase.amountPaisa -
        due.initialPaidPaisa -
        totalPayments;
  }

  // =====================================
  // DUE PAYMENTS
  // =====================================

  Stream<List<DuePayment>> watchDuePayments(int dueId) {
    return (select(duePayments)
          ..where((payment) => payment.dueId.equals(dueId))
          ..orderBy([
            (payment) => OrderingTerm.desc(payment.date),
          ]))
        .watch();
  }

  Stream<List<DuePayment>> watchAllDuePayments() {
    return (select(duePayments)
          ..orderBy([
            (payment) => OrderingTerm.desc(payment.date),
          ]))
        .watch();
  }

  Future<void> addDuePayment({
    required int dueId,
    required int accountId,
    required int amountPaisa,
    required DateTime date,
    String? note,
  }) async {
    if (amountPaisa <= 0) {
      throw ArgumentError(
        'Payment must be greater than zero.',
      );
    }

    await transaction(() async {
      final due = await (select(dues)
            ..where((d) => d.id.equals(dueId)))
          .getSingleOrNull();

      if (due == null) {
        throw StateError('Due record not found.');
      }

      final purchase = await (select(transactions)
            ..where((t) => t.id.equals(due.transactionId)))
          .getSingleOrNull();

      if (purchase == null) {
        throw StateError('Purchase transaction not found.');
      }

      final previousPayments = await (select(duePayments)
            ..where((payment) => payment.dueId.equals(dueId)))
          .get();

      final alreadyPaid = previousPayments.fold<int>(
        0,
        (total, payment) => total + payment.amountPaisa,
      );

      final outstanding = purchase.amountPaisa -
          due.initialPaidPaisa -
          alreadyPaid;

      if (outstanding <= 0 || amountPaisa > outstanding) {
        throw StateError(
          'Payment exceeds the outstanding due.',
        );
      }

      await _checkAccountBalance(
        accountId: accountId,
        outgoingAmountPaisa: amountPaisa,
      );

      await into(duePayments).insert(
        DuePaymentsCompanion.insert(
          dueId: dueId,
          accountId: accountId,
          amountPaisa: amountPaisa,
          date: date,
          note: Value(note),
        ),
      );
    });
  }

  Future<Map<int, int>> addStoreDuePayment({
    required String storeName,
    required int accountId,
    required int amountPaisa,
    required DateTime date,
    String? note,
    Map<int, int>? allocations,
  }) async {
    if (storeName.trim().isEmpty || amountPaisa <= 0) {
      throw ArgumentError(
        'Invalid store payment information.',
      );
    }

    return transaction(() async {
      await _checkAccountBalance(
        accountId: accountId,
        outgoingAmountPaisa: amountPaisa,
      );

      final storeDues = await (select(dues)
            ..where((d) => d.storeName.equals(storeName.trim())))
          .get();

      final balances = <_StoreDueBalance>[];

      for (final due in storeDues) {
        final purchase = await (select(transactions)
              ..where((t) => t.id.equals(due.transactionId)))
            .getSingleOrNull();

        if (purchase == null) continue;

        final previousPayments = await (select(duePayments)
              ..where((payment) => payment.dueId.equals(due.id)))
            .get();

        final alreadyPaid = previousPayments.fold<int>(
          0,
          (total, payment) => total + payment.amountPaisa,
        );

        final outstanding = purchase.amountPaisa -
            due.initialPaidPaisa -
            alreadyPaid;

        if (outstanding > 0) {
          balances.add(
            _StoreDueBalance(
              dueId: due.id,
              purchaseDate: purchase.date,
              outstanding: outstanding,
            ),
          );
        }
      }

      balances.sort((a, b) {
        final dateComparison =
            a.purchaseDate.compareTo(b.purchaseDate);

        if (dateComparison != 0) return dateComparison;

        return a.dueId.compareTo(b.dueId);
      });

      final totalOutstanding = balances.fold<int>(
        0,
        (total, item) => total + item.outstanding,
      );

      if (amountPaisa > totalOutstanding) {
        throw StateError(
          'Payment exceeds the store outstanding amount.',
        );
      }

      final result = <int, int>{};

      if (allocations == null) {
        var remaining = amountPaisa;

        for (final item in balances) {
          if (remaining <= 0) break;

          final payment = remaining > item.outstanding
              ? item.outstanding
              : remaining;

          result[item.dueId] = payment;
          remaining -= payment;
        }
      } else {
        final validDueIds =
            balances.map((item) => item.dueId).toSet();

        for (final entry in allocations.entries) {
          if (!validDueIds.contains(entry.key)) {
            throw StateError(
              'Invalid purchase selected for allocation.',
            );
          }

          if (entry.value < 0) {
            throw StateError(
              'Allocation cannot be negative.',
            );
          }

          final balance = balances.firstWhere(
            (item) => item.dueId == entry.key,
          );

          if (entry.value > balance.outstanding) {
            throw StateError(
              'Allocation exceeds a purchase outstanding amount.',
            );
          }

          if (entry.value > 0) {
            result[entry.key] = entry.value;
          }
        }

        final allocatedTotal = result.values.fold<int>(
          0,
          (total, value) => total + value,
        );

        if (allocatedTotal != amountPaisa) {
          throw StateError(
            'The allocations must equal the total payment.',
          );
        }
      }

      for (final entry in result.entries) {
        await into(duePayments).insert(
          DuePaymentsCompanion.insert(
            dueId: entry.key,
            accountId: accountId,
            amountPaisa: entry.value,
            date: date,
            note: Value(note),
          ),
        );
      }

      return result;
    });
  }
}

// =====================================
// CREDIT CARD DUE DATE REMINDER HELPER
// =====================================

class CreditCardDueDateReminder {
  final CreditCardDueDate dueDate;
  final String cardName;

  const CreditCardDueDateReminder({
    required this.dueDate,
    required this.cardName,
  });
}

// =====================================
// STORE DUE BALANCE HELPER
// =====================================

class _StoreDueBalance {
  final int dueId;
  final DateTime purchaseDate;
  final int outstanding;

  const _StoreDueBalance({
    required this.dueId,
    required this.purchaseDate,
    required this.outstanding,
  });
}

// =====================================
// DATABASE CONNECTION
// =====================================

LazyDatabase _openConnection(String databasePath) {
  return LazyDatabase(() async {
    final file = File(databasePath);

    await file.parent.create(recursive: true);

    return NativeDatabase.createInBackground(file);
  });
}
