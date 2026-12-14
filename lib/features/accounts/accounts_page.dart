
// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

import '../../shared/database_instance.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/money_formatter.dart';
import 'new_transfer_page.dart';
import 'transfer_history_page.dart';
import 'account_reconciliation_page.dart';
import 'account_adjustment_history_page.dart';
import 'credit_card_due_dates_page.dart';
import 'credit_card_details_page.dart';

class AccountsPage extends StatelessWidget {
  const AccountsPage({super.key});

  static const Color primary = Color(0xFF4FA38D);
  static const Color background = Color(0xFFF8F9F2);
  static const Color accent = Color(0xFFFFB900);
  static const Color darkText = Color(0xFF414331);

  // =====================================
  // ADD REGULAR ACCOUNT
  // =====================================

  Future<void> addAccount(BuildContext context) async {
    final nameController = TextEditingController();
    final balanceController = TextEditingController();

    try {
      await showDialog(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Add Account'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Account name',
                  hintText: 'e.g. Cash, bKash, Bank',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: balanceController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Opening balance (taka)',
                  hintText: 'e.g. 5000',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final name = nameController.text.trim();
                final balance = int.tryParse(
                  balanceController.text.trim(),
                );

                if (name.isEmpty || balance == null || balance < 0) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text('Enter a valid name and balance.'),
                    ),
                  );
                  return;
                }

                try {
                  await database.addAccount(
                    name: name,
                    openingBalancePaisa: balance * 100,
                  );

                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                  }
                } catch (e) {
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      SnackBar(
                        content: Text('Could not save account: $e'),
                      ),
                    );
                  }
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      );
    } finally {
      nameController.dispose();
      balanceController.dispose();
    }
  }

  // =====================================
  // ADD CREDIT CARD
  // =====================================

  Future<void> addCreditCard(BuildContext context) async {
    final nameController = TextEditingController();
    final bankController = TextEditingController();
    final limitController = TextEditingController();
    final outstandingController = TextEditingController();

    try {
      await showDialog(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Add Credit Card'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Card name',
                    hintText: 'e.g. Visa Credit Card',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bankController,
                  decoration: const InputDecoration(
                    labelText: 'Issuing bank',
                    hintText: 'e.g. BRAC Bank',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: limitController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Credit limit (taka)',
                    hintText: 'e.g. 100000',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: outstandingController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Current outstanding (taka)',
                    hintText: 'e.g. 15000',
                    helperText: 'Enter 0 if the card has no existing debt.',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final name = nameController.text.trim();
                final bank = bankController.text.trim();
                final limit = int.tryParse(limitController.text.trim());
                final outstanding = int.tryParse(
                  outstandingController.text.trim().isEmpty
                      ? '0'
                      : outstandingController.text.trim(),
                );

                if (name.isEmpty ||
                    bank.isEmpty ||
                    limit == null ||
                    limit <= 0 ||
                    outstanding == null ||
                    outstanding < 0 ||
                    outstanding > limit) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Enter valid card details. Outstanding '
                        'cannot exceed the credit limit.',
                      ),
                    ),
                  );
                  return;
                }

                try {
                  await database.addAccount(
                    name: name,
                    accountType: 'creditCard',
                    bankName: bank,
                    creditLimitPaisa: limit * 100,
                    openingBalancePaisa: outstanding * 100,
                  );

                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                  }
                } catch (e) {
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      SnackBar(
                        content: Text('Could not save credit card: $e'),
                      ),
                    );
                  }
                }
              },
              child: const Text('Save Card'),
            ),
          ],
        ),
      );
    } finally {
      nameController.dispose();
      bankController.dispose();
      limitController.dispose();
      outstandingController.dispose();
    }
  }

  // =====================================
  // ADD MENU
  // =====================================

  Future<void> showAddOptions(BuildContext context) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(22),
        ),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 18,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Add New',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  color: darkText,
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: primary,
                  child: Icon(
                    Icons.account_balance_wallet_outlined,
                    color: Colors.white,
                  ),
                ),
                title: const Text('Regular Account'),
                subtitle: const Text('Cash, bKash, Bank, etc.'),
                onTap: () => Navigator.pop(sheetContext, 'regular'),
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFF536D9B),
                  child: Icon(
                    Icons.credit_card,
                    color: Colors.white,
                  ),
                ),
                title: const Text('Credit Card'),
                subtitle: const Text('Add a card from any bank.'),
                onTap: () => Navigator.pop(sheetContext, 'creditCard'),
              ),
            ],
          ),
        ),
      ),
    );

    if (!context.mounted) return;

    if (choice == 'regular') {
      await addAccount(context);
    } else if (choice == 'creditCard') {
      await addCreditCard(context);
    }
  }

  // =====================================
  // CONFIRM AND DELETE REGULAR ACCOUNT
  // =====================================

  Future<bool> confirmDelete(
    BuildContext context,
    Account account,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete account?'),
        content: Text(
          'Are you sure you want to delete "${account.name}"?\n\n'
          'An account used by transactions, due payments, '
          'transfers, Borrow & Lend records, or balance adjustments '
          'cannot be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return false;

    try {
      final deleted = await database.deleteAccountIfUnused(account.id);

      if (!context.mounted) return deleted;

      if (!deleted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Cannot delete this account because it is used '
              'by transactions, due payments, transfers, '
              'Borrow & Lend records, or balance adjustments.',
            ),
          ),
        );

        return false;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account deleted.')),
      );

      return true;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete account: $e')),
        );
      }

      return false;
    }
  }

  // =====================================
  // CONFIRM AND DELETE CREDIT CARD
  // =====================================

  Future<bool> confirmDeleteCreditCard(
    BuildContext context,
    Account card,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete credit card?'),
        content: Text(
          'Are you sure you want to delete "${card.name}" '
          'from ${card.bankName ?? 'this bank'}?\n\n'
          'A credit card can only be deleted when its outstanding '
          'balance is zero and it has no financial history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete Card'),
          ),
        ],
      ),
    );

    if (confirmed != true) return false;

    try {
      final outstanding =
          await database.getCreditCardOutstanding(card.id);

      if (!context.mounted) return false;

      if (outstanding != 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'This card cannot be deleted because it has an '
              'outstanding balance or a credit balance. '
              'Settle the balance first.',
            ),
          ),
        );

        return false;
      }

      final deleted = await database.deleteAccountIfUnused(card.id);

      if (!context.mounted) return deleted;

      if (!deleted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'This card cannot be deleted because it has '
              'financial history.',
            ),
          ),
        );

        return false;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Credit card deleted.')),
      );

      return true;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not delete credit card: $e'),
          ),
        );
      }

      return false;
    }
  }

  // =====================================
  // REGULAR ACCOUNT BALANCE
  // =====================================

  int accountBalance(
    Account account,
    List<Transaction> transactions,
    List<DuePayment> duePayments,
    List<Transfer> transfers,
    List<BorrowLend> borrowLends,
    List<BorrowLendPayment> borrowLendPayments,
    List<AccountAdjustment> accountAdjustments,
  ) {
    final transactionBalance = transactions
        .where((t) => t.accountId == account.id)
        .fold<int>(
      account.openingBalancePaisa,
      (total, item) {
        if (item.type == 'income') {
          return total + item.paidAmountPaisa;
        }

        if (item.type == 'expense') {
          return total - item.paidAmountPaisa;
        }

        return total;
      },
    );

    final totalDuePayments = duePayments
        .where((payment) => payment.accountId == account.id)
        .fold<int>(
      0,
      (total, payment) => total + payment.amountPaisa,
    );

    final outgoingTransfers = transfers
        .where((transfer) => transfer.fromAccountId == account.id)
        .fold<int>(
      0,
      (total, transfer) => total + transfer.amountPaisa,
    );

    final incomingTransfers = transfers
        .where((transfer) => transfer.toAccountId == account.id)
        .fold<int>(
      0,
      (total, transfer) => total + transfer.amountPaisa,
    );

    final borrowedAmount = borrowLends
        .where(
          (item) =>
              item.accountId == account.id &&
              item.type == 'borrow' &&
              item.affectsAccountBalance,
        )
        .fold<int>(
      0,
      (total, item) => total + item.amountPaisa,
    );

    final lentAmount = borrowLends
        .where(
          (item) =>
              item.accountId == account.id &&
              item.type == 'lend' &&
              item.affectsAccountBalance,
        )
        .fold<int>(
      0,
      (total, item) => total + item.amountPaisa,
    );

    final borrowedRepayments = borrowLendPayments
        .where((payment) => payment.accountId == account.id)
        .where((payment) {
          return borrowLends.any(
            (item) =>
                item.id == payment.borrowLendId &&
                item.type == 'borrow',
          );
        })
        .fold<int>(
      0,
      (total, payment) => total + payment.amountPaisa,
    );

    final lentRepayments = borrowLendPayments
        .where((payment) => payment.accountId == account.id)
        .where((payment) {
          return borrowLends.any(
            (item) =>
                item.id == payment.borrowLendId &&
                item.type == 'lend',
          );
        })
        .fold<int>(
      0,
      (total, payment) => total + payment.amountPaisa,
    );

    final totalAdjustments = accountAdjustments
        .where((item) => item.accountId == account.id)
        .fold<int>(
      0,
      (total, item) => total + item.amountPaisa,
    );

    return transactionBalance -
        totalDuePayments -
        outgoingTransfers +
        incomingTransfers +
        borrowedAmount -
        lentAmount -
        borrowedRepayments +
        lentRepayments +
        totalAdjustments;
  }

  // =====================================
  // ACCOUNT ICON
  // =====================================

  IconData accountIcon(String name) {
    final value = name.toLowerCase();

    if (value.contains('cash')) {
      return Icons.payments_outlined;
    }

    if (value.contains('bkash') || value.contains('nagad')) {
      return Icons.account_balance_wallet_outlined;
    }

    if (value.contains('bank')) {
      return Icons.account_balance_outlined;
    }

    return Icons.wallet_outlined;
  }

  // =====================================
  // ACCOUNT COLOR
  // =====================================

  Color accountColor(String name) {
    final value = name.toLowerCase();

    if (value.contains('cash')) {
      return const Color(0xFF91B58F);
    }

    if (value.contains('bkash')) {
      return const Color(0xFFE83E8C);
    }

    if (value.contains('nagad')) {
      return const Color(0xFFE87532);
    }

    if (value.contains('bank')) {
      return const Color(0xFF4F83C2);
    }

    return primary;
  }

  // =====================================
  // ACCOUNT ACTION MENU
  // =====================================

  Widget accountActionMenu(
    BuildContext context,
    Account account,
    int balance,
  ) {
    return PopupMenuButton<String>(
      icon: const Icon(
        Icons.more_vert,
        color: darkText,
      ),
      onSelected: (value) {
        if (value == 'reconcile') {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => AccountReconciliationPage(
                account: account,
                currentBalancePaisa: balance,
              ),
            ),
          );
        } else if (value == 'history') {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => AccountAdjustmentHistoryPage(
                account: account,
              ),
            ),
          );
        }
      },
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: 'reconcile',
          child: Row(
            children: [
              Icon(
                Icons.account_balance_wallet_outlined,
                color: primary,
              ),
              SizedBox(width: 10),
              Text('Reconcile Balance'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'history',
          child: Row(
            children: [
              Icon(Icons.history, color: primary),
              SizedBox(width: 10),
              Text('Adjustment History'),
            ],
          ),
        ),
      ],
    );
  }

  // =====================================
  // CREDIT CARD ITEM
  // =====================================

  Widget creditCardItem(BuildContext context, Account card) {
    return FutureBuilder<int>(
      future: database.getCreditCardOutstanding(card.id),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Card(
            margin: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 6,
            ),
            child: ListTile(
              leading: const Icon(
                Icons.credit_card,
                color: primary,
              ),
              title: Text(card.name),
              subtitle: const Text('Could not load card balance.'),
            ),
          );
        }

        if (!snapshot.hasData) {
          return Card(
            margin: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 6,
            ),
            child: const Padding(
              padding: EdgeInsets.all(18),
              child: Center(
                child: CircularProgressIndicator(),
              ),
            ),
          );
        }

        final outstanding = snapshot.data!;
        final available = card.creditLimitPaisa - outstanding;

        final usedPercentage = card.creditLimitPaisa > 0
            ? (outstanding / card.creditLimitPaisa)
                .clamp(0.0, 1.0)
                .toDouble()
            : 0.0;

        return Dismissible(
          key: ValueKey('credit_card_${card.id}'),
          direction: DismissDirection.endToStart,
          background: Container(
            margin: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 7,
            ),
            decoration: BoxDecoration(
              color: Colors.red,
              borderRadius: BorderRadius.circular(17),
            ),
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 24),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.delete_outline,
                  color: Colors.white,
                  size: 30,
                ),
                SizedBox(height: 4),
                Text(
                  'Delete Card',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          confirmDismiss: (_) async {
            return confirmDeleteCreditCard(context, card);
          },
          onDismissed: (_) {},
          child: Card(
            color: Colors.white,
            elevation: 2,
            margin: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 7,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(17),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CreditCardDetailsPage(account: card),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE9EFF8),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.credit_card,
                            color: Color(0xFF536D9B),
                            size: 27,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                card.name,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  color: darkText,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                card.bankName ?? 'Credit Card',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.verified_user_outlined,
                          color: primary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Outstanding Balance',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatMoney(outstanding),
                      style: const TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.w700,
                        color: darkText,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: usedPercentage,
                        minHeight: 8,
                        backgroundColor: const Color(0xFFE8EAE5),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _CardAmountInfo(
                            label: 'Available Credit',
                            amount: formatMoney(available),
                            amountColor:
                                available < 0 ? Colors.red : primary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _CardAmountInfo(
                            label: 'Credit Limit',
                            amount: formatMoney(card.creditLimitPaisa),
                            amountColor: darkText,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // =====================================
  // REGULAR ACCOUNT CARD
  // =====================================

  Widget regularAccountItem(
    BuildContext context,
    Account account,
    int balance,
  ) {
    final color = accountColor(account.name);

    return Dismissible(
      key: ValueKey(account.id),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: Colors.red,
          borderRadius: BorderRadius.circular(17),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.delete_outline,
              color: Colors.white,
              size: 30,
            ),
            SizedBox(height: 4),
            Text(
              'Delete',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      confirmDismiss: (_) async {
        return confirmDelete(context, account);
      },
      onDismissed: (_) {},
      child: Card(
        color: Colors.white,
        elevation: 2,
        margin: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 6,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(17),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 15,
            vertical: 8,
          ),
          leading: CircleAvatar(
            radius: 23,
            backgroundColor: color,
            child: Icon(
              accountIcon(account.name),
              color: Colors.white,
              size: 24,
            ),
          ),
          title: Text(
            account.name,
            style: const TextStyle(
              fontSize: 18,
              color: Colors.black,
              fontWeight: FontWeight.w500,
            ),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                formatMoney(balance),
                style: const TextStyle(
                  fontSize: 17,
                  color: darkText,
                  fontWeight: FontWeight.w500,
                ),
              ),
              accountActionMenu(context, account, balance),
            ],
          ),
        ),
      ),
    );
  }

  // =====================================
  // MAIN PAGE
  // =====================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: StreamBuilder<List<Account>>(
        stream: database.watchAccounts(),
        builder: (context, accountSnapshot) {
          if (accountSnapshot.hasError) {
            return Center(
              child: Text('Error: ${accountSnapshot.error}'),
            );
          }

          if (!accountSnapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          final regularAccounts = accountSnapshot.data!
              .where((account) => account.accountType == 'regular')
              .toList();

          return StreamBuilder<List<Transaction>>(
            stream: database.watchTransactions(),
            builder: (context, transactionSnapshot) {
              if (transactionSnapshot.hasError) {
                return Center(
                  child: Text('Error: ${transactionSnapshot.error}'),
                );
              }

              if (!transactionSnapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              final transactions = transactionSnapshot.data!;

              return StreamBuilder<List<DuePayment>>(
                stream: database.watchAllDuePayments(),
                builder: (context, paymentSnapshot) {
                  if (paymentSnapshot.hasError) {
                    return Center(
                      child: Text('Error: ${paymentSnapshot.error}'),
                    );
                  }

                  if (!paymentSnapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(),
                    );
                  }

                  final duePayments = paymentSnapshot.data!;

                  return StreamBuilder<List<Transfer>>(
                    stream: database.watchTransfers(),
                    builder: (context, transferSnapshot) {
                      if (transferSnapshot.hasError) {
                        return Center(
                          child: Text('Error: ${transferSnapshot.error}'),
                        );
                      }

                      if (!transferSnapshot.hasData) {
                        return const Center(
                          child: CircularProgressIndicator(),
                        );
                      }

                      final transfers = transferSnapshot.data!;

                      return StreamBuilder<List<BorrowLend>>(
                        stream: database.watchBorrowLends(),
                        builder: (context, borrowLendSnapshot) {
                          if (borrowLendSnapshot.hasError) {
                            return Center(
                              child: Text(
                                'Error: ${borrowLendSnapshot.error}',
                              ),
                            );
                          }

                          if (!borrowLendSnapshot.hasData) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }

                          final borrowLends = borrowLendSnapshot.data!;

                          return StreamBuilder<List<BorrowLendPayment>>(
                            stream: database.watchAllBorrowLendPayments(),
                            builder: (context, borrowPaymentSnapshot) {
                              if (borrowPaymentSnapshot.hasError) {
                                return Center(
                                  child: Text(
                                    'Error: ${borrowPaymentSnapshot.error}',
                                  ),
                                );
                              }

                              if (!borrowPaymentSnapshot.hasData) {
                                return const Center(
                                  child: CircularProgressIndicator(),
                                );
                              }

                              final borrowLendPayments =
                                  borrowPaymentSnapshot.data!;

                              return StreamBuilder<List<AccountAdjustment>>(
                                stream: database.watchAllAccountAdjustments(),
                                builder: (context, adjustmentSnapshot) {
                                  if (adjustmentSnapshot.hasError) {
                                    return Center(
                                      child: Text(
                                        'Error: ${adjustmentSnapshot.error}',
                                      ),
                                    );
                                  }

                                  if (!adjustmentSnapshot.hasData) {
                                    return const Center(
                                      child: CircularProgressIndicator(),
                                    );
                                  }

                                  final accountAdjustments =
                                      adjustmentSnapshot.data!;

                                  final totalBalance =
                                      regularAccounts.fold<int>(
                                    0,
                                    (total, account) {
                                      return total +
                                          accountBalance(
                                            account,
                                            transactions,
                                            duePayments,
                                            transfers,
                                            borrowLends,
                                            borrowLendPayments,
                                            accountAdjustments,
                                          );
                                    },
                                  );

                                  return ListView(
                                    padding: const EdgeInsets.only(
                                      top: 38,
                                      bottom: 100,
                                    ),
                                    children: [
                                      const Center(
                                        child: Text(
                                          'My Accounts Total:',
                                          style: TextStyle(
                                            fontSize: 22,
                                            color: Colors.black54,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Center(
                                        child: Text(
                                          formatMoney(totalBalance),
                                          style: const TextStyle(
                                            fontSize: 36,
                                            fontWeight: FontWeight.w600,
                                            color: darkText,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 32),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: _Shortcut(
                                              icon: Icons.history,
                                              title: 'Transfer history',
                                              onTap: () {
                                                Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        const TransferHistoryPage(),
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                          Expanded(
                                            child: _Shortcut(
                                              icon: Icons.swap_horiz,
                                              title: 'New transfer',
                                              onTap: () {
                                                Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        const NewTransferPage(),
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                        ],
                                      ),

                                      // CREDIT CARD DUE DATE SHORTCUT

                                      const SizedBox(height: 20),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 18,
                                        ),
                                        child: _Shortcut(
                                          icon: Icons.event_available,
                                          title:
                                              'Credit Card Due Dates & Reminders',
                                          onTap: () {
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    const CreditCardDueDatesPage(),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                      const SizedBox(height: 28),

                                      // REGULAR ACCOUNTS SECTION

                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 18,
                                        ),
                                        child: Row(
                                          children: [
                                            const Expanded(
                                              child: Text(
                                                'My Accounts',
                                                style: TextStyle(
                                                  fontSize: 20,
                                                  fontWeight: FontWeight.w700,
                                                  color: darkText,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              '${regularAccounts.length} accounts',
                                              style: const TextStyle(
                                                color: Colors.black54,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      if (regularAccounts.isEmpty)
                                        const Padding(
                                          padding: EdgeInsets.all(24),
                                          child: Center(
                                            child: Text(
                                              'No regular accounts yet.',
                                            ),
                                          ),
                                        ),
                                      ...regularAccounts.map((account) {
                                        final balance = accountBalance(
                                          account,
                                          transactions,
                                          duePayments,
                                          transfers,
                                          borrowLends,
                                          borrowLendPayments,
                                          accountAdjustments,
                                        );

                                        return regularAccountItem(
                                          context,
                                          account,
                                          balance,
                                        );
                                      }),
                                      const SizedBox(height: 28),

                                      // CREDIT CARDS SECTION

                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 18,
                                        ),
                                        child: Row(
                                          children: [
                                            const Expanded(
                                              child: Text(
                                                'Credit Cards',
                                                style: TextStyle(
                                                  fontSize: 20,
                                                  fontWeight: FontWeight.w700,
                                                  color: darkText,
                                                ),
                                              ),
                                            ),
                                            StreamBuilder<List<Account>>(
                                              stream: database.watchCreditCards(),
                                              builder: (context, snapshot) {
                                                final count =
                                                    snapshot.data?.length ?? 0;

                                                return Text(
                                                  '$count cards',
                                                  style: const TextStyle(
                                                    color: Colors.black54,
                                                    fontSize: 13,
                                                  ),
                                                );
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      StreamBuilder<List<Account>>(
                                        stream: database.watchCreditCards(),
                                        builder: (context, cardSnapshot) {
                                          if (cardSnapshot.hasError) {
                                            return Padding(
                                              padding: const EdgeInsets.all(20),
                                              child: Text(
                                                'Could not load credit cards: '
                                                '${cardSnapshot.error}',
                                              ),
                                            );
                                          }

                                          if (!cardSnapshot.hasData) {
                                            return const Padding(
                                              padding: EdgeInsets.all(20),
                                              child: Center(
                                                child:
                                                    CircularProgressIndicator(),
                                              ),
                                            );
                                          }

                                          final cards = cardSnapshot.data!;

                                          if (cards.isEmpty) {
                                            return const Padding(
                                              padding: EdgeInsets.all(24),
                                              child: Center(
                                                child: Text(
                                                  'No credit cards added yet.',
                                                ),
                                              ),
                                            );
                                          }

                                          return Column(
                                            children: cards
                                                .map(
                                                  (card) => creditCardItem(
                                                    context,
                                                    card,
                                                  ),
                                                )
                                                .toList(),
                                          );
                                        },
                                      ),
                                    ],
                                  );
                                },
                              );
                            },
                          );
                        },
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        mini: false,
        shape: const CircleBorder(),
        backgroundColor: accent,
        foregroundColor: darkText,
        elevation: 5,
        onPressed: () => showAddOptions(context),
        child: const Icon(Icons.add, size: 32),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }
}

// =====================================
// CREDIT CARD AMOUNT INFORMATION
// =====================================

class _CardAmountInfo extends StatelessWidget {
  final String label;
  final String amount;
  final Color amountColor;

  const _CardAmountInfo({
    required this.label,
    required this.amount,
    required this.amountColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: Colors.black54,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          amount,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: amountColor,
          ),
        ),
      ],
    );
  }
}

// =====================================
// TRANSFER SHORTCUT WIDGET
// =====================================

class _Shortcut extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  const _Shortcut({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AccountsPage.primary,
              borderRadius: BorderRadius.circular(21),
            ),
            child: Icon(
              icon,
              color: Colors.white,
              size: 32,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              color: AccountsPage.darkText,
            ),
          ),
        ],
      ),
    );
  }
}
