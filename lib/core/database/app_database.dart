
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
  int get schemaVersion => 9;

  // DATABASE MIGRATION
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
            // CREDIT CARD ACCOUNT INFORMATION.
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

            // LINK CASH ADVANCE EXPENSES TO TRANSFERS.
            await m.addColumn(
              transactions,
              transactions.relatedTransferId,
            );

            // CREDIT CARD TRANSFER INFORMATION.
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

            // MONTHLY CREDIT CARD BILLING AND DUE DATES.
            await m.createTable(creditCardDueDates);
          }
        },
      );

  // ACCOUNT BALANCE VALIDATION
  //
  // Only accounts whose name contains "bank" can go negative.
  // All other accounts must have enough balance before an
  // outgoing payment, transfer, or negative adjustment.
  Future<void> _checkAccountBalance({
    required int accountId,
    required int outgoingAmountPaisa,
  }) async {
    if (outgoingAmountPaisa <= 0) {
      throw ArgumentError('Payment must be greater than zero.');
    }

    final account = await (select(accounts)
          ..where((a) => a.id.equals(accountId)))
        .getSingleOrNull();

    if (account == null) {
      throw StateError('Account not found.');
    }

    // Bank accounts are allowed to have negative balances.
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

    // Include previous transfers in the balance.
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

    // Include only borrowing and lending records
    // that actually changed the account balance.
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

    // Every repayment affects the account balance.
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

    // Include previous account balance adjustments.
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

  // ACCOUNTS
  Stream<List<Account>> watchAccounts() {
    return select(accounts).watch();
  }

  // CHECK WHETHER THIS INSTALLATION ALREADY HAS DATA.
  //
  // Used before automatic cloud restore.
  // If any table contains data, automatic restore must not
  // overwrite the existing local database.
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
        await (select(borrowLendPayments)..limit(1)).getSingleOrNull();

    final adjustmentsExist =
        await (select(accountAdjustments)..limit(1)).getSingleOrNull();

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

      // Delete monthly credit card history.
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

  Future<int> addAccount({
    required String name,
    required int openingBalancePaisa,
  }) {
    return into(accounts).insert(
      AccountsCompanion.insert(
        name: name,
        openingBalancePaisa: Value(openingBalancePaisa),
      ),
    );
  }

  // ACCOUNT ADJUSTMENTS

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

  // DELETE ACCOUNT ONLY WHEN UNUSED
  Future<bool> deleteAccountIfUnused(int accountId) async {
    return transaction(() async {
      final linkedTransactions = await (select(transactions)
            ..where((t) => t.accountId.equals(accountId)))
          .get();

      if (linkedTransactions.isNotEmpty) {
        return false;
      }

      final linkedPayments = await (select(duePayments)
            ..where((payment) => payment.accountId.equals(accountId)))
          .get();

      if (linkedPayments.isNotEmpty) {
        return false;
      }

      final linkedTransfers = await (select(transfers)
            ..where(
              (transfer) =>
                  transfer.fromAccountId.equals(accountId) |
                  transfer.toAccountId.equals(accountId),
            ))
          .get();

      if (linkedTransfers.isNotEmpty) {
        return false;
      }

      final linkedBorrowLends = await (select(borrowLends)
            ..where((item) => item.accountId.equals(accountId)))
          .get();

      if (linkedBorrowLends.isNotEmpty) {
        return false;
      }

      final linkedBorrowLendPayments =
          await (select(borrowLendPayments)
                ..where(
                  (payment) => payment.accountId.equals(accountId),
                ))
              .get();

      if (linkedBorrowLendPayments.isNotEmpty) {
        return false;
      }

      final linkedAdjustments = await (select(accountAdjustments)
            ..where((item) => item.accountId.equals(accountId)))
          .get();

      if (linkedAdjustments.isNotEmpty) {
        return false;
      }

      // Protect monthly credit card billing history.
      final linkedCreditCardDueDates =
          await (select(creditCardDueDates)
                ..where(
                  (item) => item.accountId.equals(accountId),
                ))
              .get();

      if (linkedCreditCardDueDates.isNotEmpty) {
        return false;
      }

      await (delete(accounts)
            ..where((a) => a.id.equals(accountId)))
          .go();

      return true;
    });
  }

  // CATEGORIES
  Stream<List<Category>> watchCategories({
    required String type,
  }) {
    return (select(categories)
          ..where((c) => c.type.equals(type))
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

    return into(categories).insert(
      CategoriesCompanion.insert(
        name: name.trim(),
        type: type,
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

  // STORES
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

      if (store == null) {
        return null;
      }

      await (delete(stores)
            ..where((s) => s.id.equals(storeId)))
          .go();

      return store.imagePath;
    });
  }

  // TRANSACTIONS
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
    return transaction(() async {
      if (type == 'expense') {
        await _checkAccountBalance(
          accountId: accountId,
          outgoingAmountPaisa: amountPaisa,
        );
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

  // ADD PURCHASE WITH PARTIAL OR FULL DUE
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

  // DELETE TRANSACTION AND RELATED DUE RECORDS
  Future<void> deleteTransaction(int transactionId) async {
    await transaction(() async {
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

  // TRANSFERS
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

      if (destinationAccount == null) {
        throw StateError('Destination account not found.');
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

  // BORROW & LEND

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

  // ADD BORROW OR LEND
  //
  // affectsAccountBalance = true:
  // Money moves today and changes the account balance.
  //
  // affectsAccountBalance = false:
  // Existing old debt. Records the outstanding amount
  // without changing the account balance.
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
      throw ArgumentError('Invalid borrow/lend information.');
    }

    return transaction(() async {
      final account = await (select(accounts)
            ..where((a) => a.id.equals(accountId)))
          .getSingleOrNull();

      if (account == null) {
        throw StateError('Account not found.');
      }

      // Only new lending transactions check available balance.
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

  // CALCULATE OUTSTANDING BORROW OR LEND
  //
  // Every repayment reduces the outstanding amount,
  // whether the original record was New or Existing.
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

  // ADD REPAYMENT
  //
  // Every repayment changes the selected account balance.
  Future<void> addBorrowLendPayment({
    required int borrowLendId,
    required int accountId,
    required int amountPaisa,
    required DateTime date,
    String? note,
  }) async {
    if (amountPaisa <= 0) {
      throw ArgumentError('Payment must be greater than zero.');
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

      if (account == null) {
        throw StateError('Account not found.');
      }

      // Repaying borrowed money is an outgoing payment.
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

  // DELETE COMPLETED BORROW & LEND RECORDS.
  //
  // Preserve the current balance of every affected account
  // before deleting the original record and its repayments.
  Future<bool> deleteCompletedBorrowLend(
    int borrowLendId,
  ) async {
    return transaction(() async {
      final record = await (select(borrowLends)
            ..where((item) => item.id.equals(borrowLendId)))
          .getSingleOrNull();

      if (record == null) {
        return false;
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

      if (totalPaid != record.amountPaisa) {
        return false;
      }

      final adjustments = <int, int>{};

      void addAdjustment(int accountId, int amount) {
        adjustments[accountId] =
            (adjustments[accountId] ?? 0) + amount;
      }

      // Reverse the original amount only if it changed
      // the account balance when the record was created.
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
          throw StateError('Invalid borrow/lend record type.');
        }
      } else if (record.type != 'borrow' &&
          record.type != 'lend') {
        throw StateError('Invalid borrow/lend record type.');
      }

      // All repayments affect account balances.
      // Reverse their effects before deleting them.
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
          throw StateError('An affected account was not found.');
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

  // DUES
  Stream<List<Due>> watchDues() {
    return (select(dues)
          ..orderBy([
            (d) => OrderingTerm.desc(d.createdAt),
          ]))
        .watch();
  }

  // CALCULATE OUTSTANDING AMOUNT FOR A DUE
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

  // DUE PAYMENTS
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

  // ADD PAYMENT TOWARDS AN INDIVIDUAL PURCHASE
  Future<void> addDuePayment({
    required int dueId,
    required int accountId,
    required int amountPaisa,
    required DateTime date,
    String? note,
  }) async {
    if (amountPaisa <= 0) {
      throw ArgumentError('Payment must be greater than zero.');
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

  // PAY AN ENTIRE STORE
  Future<Map<int, int>> addStoreDuePayment({
    required String storeName,
    required int accountId,
    required int amountPaisa,
    required DateTime date,
    String? note,
    Map<int, int>? allocations,
  }) async {
    if (storeName.trim().isEmpty || amountPaisa <= 0) {
      throw ArgumentError('Invalid store payment information.');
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

        if (purchase == null) {
          continue;
        }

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

      // Oldest purchase first.
      balances.sort((a, b) {
        final dateComparison =
            a.purchaseDate.compareTo(b.purchaseDate);

        if (dateComparison != 0) {
          return dateComparison;
        }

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
        // AUTOMATIC OLDEST-FIRST ALLOCATION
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
        // MANUAL ALLOCATION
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

      // SAVE EACH PURCHASE PAYMENT SEPARATELY.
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

// STORE DUE BALANCE HELPER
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

// DATABASE CONNECTION
LazyDatabase _openConnection(String databasePath) {
  return LazyDatabase(() async {
    final file = File(databasePath);

    await file.parent.create(recursive: true);

    return NativeDatabase.createInBackground(file);
  });
}
