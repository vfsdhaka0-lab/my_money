
 // ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

import '../../core/database/app_database.dart';
import '../../shared/database_instance.dart';

class NewTransferPage extends StatefulWidget {
  const NewTransferPage({super.key});

  @override
  State<NewTransferPage> createState() => _NewTransferPageState();
}

class _NewTransferPageState extends State<NewTransferPage> {
  static const Color primary = Color(0xFF4FA38D);
  static const Color background = Color(0xFFF8F9F2);
  static const Color darkText = Color(0xFF414331);

  final amountController = TextEditingController();
  final feeController = TextEditingController();
  final interestController = TextEditingController();
  final noteController = TextEditingController();

  // regular, cashAdvance, or cardBillPayment.
  // Keep these internal database values unchanged.
  String transferType = 'regular';

  int? fromAccountId;
  int? toAccountId;

  DateTime selectedDate = DateTime.now();

  bool isSaving = false;

  @override
  void dispose() {
    amountController.dispose();
    feeController.dispose();
    interestController.dispose();
    noteController.dispose();
    super.dispose();
  }

  Future<void> selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );

    if (picked != null && mounted) {
      setState(() {
        selectedDate = picked;
      });
    }
  }

  int? parseAmount(String value, {bool optional = false}) {
    final text = value.trim();

    if (text.isEmpty && optional) return 0;

    final amount = double.tryParse(text);

    if (amount == null || !amount.isFinite || amount < 0) {
      return null;
    }

    if (!optional && amount <= 0) {
      return null;
    }

    if (amount > 90000000000000) {
      return null;
    }

    final paisa = (amount * 100).round();

    if (!optional && paisa <= 0) {
      return null;
    }

    return paisa;
  }

  Future<void> saveTransfer() async {
    if (fromAccountId == null || toAccountId == null) {
      showMessage('Please select both accounts.');
      return;
    }

    if (fromAccountId == toAccountId) {
      showMessage('Please select two different accounts.');
      return;
    }

    final amountPaisa = parseAmount(amountController.text);

    if (amountPaisa == null) {
      showMessage('Enter a valid transfer amount.');
      return;
    }

    final feePaisa = transferType == 'cashAdvance'
        ? parseAmount(feeController.text, optional: true)
        : 0;

    final interestPaisa = transferType == 'cashAdvance'
        ? parseAmount(interestController.text, optional: true)
        : 0;

    if (feePaisa == null || interestPaisa == null) {
      showMessage('Enter valid fee and interest amounts.');
      return;
    }

    setState(() {
      isSaving = true;
    });

    try {
      final note = noteController.text.trim().isEmpty
          ? null
          : noteController.text.trim();

      if (transferType == 'regular') {
        await database.addTransfer(
          fromAccountId: fromAccountId!,
          toAccountId: toAccountId!,
          amountPaisa: amountPaisa,
          date: selectedDate,
          note: note,
        );
      } else if (transferType == 'cashAdvance') {
        await database.addCreditCardCashAdvance(
          cardAccountId: fromAccountId!,
          destinationAccountId: toAccountId!,
          amountPaisa: amountPaisa,
          cashAdvanceFeePaisa: feePaisa,
          interestPaisa: interestPaisa,
          date: selectedDate,
          note: note,
        );
      } else {
        await database.addCreditCardBillPayment(
          sourceAccountId: fromAccountId!,
          cardAccountId: toAccountId!,
          amountPaisa: amountPaisa,
          date: selectedDate,
          note: note,
        );
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            transferType == 'cashAdvance'
                ? 'Credit card fund transfer completed successfully.'
                : transferType == 'cardBillPayment'
                    ? 'Credit card bill payment completed.'
                    : 'Transfer completed successfully.',
          ),
        ),
      );

      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;

      showMessage(
        e.toString().replaceFirst('Bad state: ', ''),
      );
    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
      ),
    );
  }

  String formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  String get pageTitle {
    switch (transferType) {
      case 'cashAdvance':
        return 'Credit Card Fund Transfer';
      case 'cardBillPayment':
        return 'Credit Card Bill Payment';
      default:
        return 'New Transfer';
    }
  }

  String get fromLabel {
    switch (transferType) {
      case 'cashAdvance':
        return 'Credit Card';
      case 'cardBillPayment':
        return 'Pay from account';
      default:
        return 'From account';
    }
  }

  String get toLabel {
    switch (transferType) {
      case 'cashAdvance':
        return 'Deposit to account';
      case 'cardBillPayment':
        return 'Credit Card';
      default:
        return 'To account';
    }
  }

  String get amountLabel {
    switch (transferType) {
      case 'cashAdvance':
        return 'Fund transfer amount (taka)';
      case 'cardBillPayment':
        return 'Bill payment amount (taka)';
      default:
        return 'Amount (taka)';
    }
  }

  String get saveButtonLabel {
    switch (transferType) {
      case 'cashAdvance':
        return 'Transfer to Account';
      case 'cardBillPayment':
        return 'Pay Credit Card Bill';
      default:
        return 'Transfer Money';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: Text(pageTitle),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
        toolbarHeight: 56,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            bottom: Radius.circular(30),
          ),
        ),
      ),
      body: StreamBuilder<List<Account>>(
        stream: database.watchAccounts(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text('Error: ${snapshot.error}'),
            );
          }

          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          final allAccounts = snapshot.data!;

          final regularAccounts = allAccounts
              .where((account) => account.accountType == 'regular')
              .toList();

          final creditCards = allAccounts
              .where((account) => account.accountType == 'creditCard')
              .toList();

          final List<Account> fromAccounts;
          final List<Account> toAccounts;

          switch (transferType) {
            case 'cashAdvance':
              fromAccounts = creditCards;
              toAccounts = regularAccounts;
              break;

            case 'cardBillPayment':
              fromAccounts = regularAccounts;
              toAccounts = creditCards;
              break;

            default:
              fromAccounts = regularAccounts;
              toAccounts = regularAccounts;
          }

          if (fromAccounts.isEmpty || toAccounts.isEmpty) {
            return _buildEmptyState();
          }

          // Keep selected accounts valid if an account is deleted.
          if (!fromAccounts.any((a) => a.id == fromAccountId)) {
            fromAccountId = fromAccounts.first.id;
          }

          if (!toAccounts.any((a) => a.id == toAccountId) ||
              toAccountId == fromAccountId) {
            toAccountId = toAccounts.firstWhere(
              (a) => a.id != fromAccountId,
              orElse: () => toAccounts.first,
            ).id;
          }

          // Regular transfers need two different accounts.
          if (transferType == 'regular' && regularAccounts.length < 2) {
            return _buildEmptyState();
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),

                _buildTransferTypeSelector(),

                const SizedBox(height: 24),

                Text(
                  transferType == 'cashAdvance'
                      ? 'Transfer money from your credit card to an account.'
                      : transferType == 'cardBillPayment'
                          ? 'Pay your credit card bill from an account.'
                          : 'Transfer money between your regular accounts.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    color: darkText,
                    fontWeight: FontWeight.w500,
                  ),
                ),

                const SizedBox(height: 28),

                // FROM ACCOUNT

                DropdownButtonFormField<int>(
                  value: fromAccountId,
                  decoration: InputDecoration(
                    labelText: fromLabel,
                    prefixIcon: Icon(
                      transferType == 'cashAdvance'
                          ? Icons.credit_card
                          : Icons.account_balance_wallet,
                    ),
                    border: const OutlineInputBorder(),
                  ),
                  items: fromAccounts.map((account) {
                    final label = transferType == 'cashAdvance'
                        ? '${account.name} (${account.bankName ?? 'Credit Card'})'
                        : account.name;

                    return DropdownMenuItem<int>(
                      value: account.id,
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: isSaving
                      ? null
                      : (value) {
                          if (value == null) return;

                          setState(() {
                            fromAccountId = value;

                            if (toAccountId == value) {
                              toAccountId = toAccounts.firstWhere(
                                (a) => a.id != value,
                                orElse: () => toAccounts.first,
                              ).id;
                            }
                          });
                        },
                ),

                const SizedBox(height: 16),

                const Center(
                  child: Icon(
                    Icons.arrow_downward_rounded,
                    color: primary,
                    size: 32,
                  ),
                ),

                const SizedBox(height: 16),

                // TO ACCOUNT

                DropdownButtonFormField<int>(
                  value: toAccountId,
                  decoration: InputDecoration(
                    labelText: toLabel,
                    prefixIcon: Icon(
                      transferType == 'cardBillPayment'
                          ? Icons.credit_card
                          : Icons.account_balance,
                    ),
                    border: const OutlineInputBorder(),
                  ),
                  items: toAccounts
                      .where((account) =>
                          transferType != 'regular' ||
                          account.id != fromAccountId)
                      .map((account) {
                    final label = transferType == 'cardBillPayment'
                        ? '${account.name} (${account.bankName ?? 'Credit Card'})'
                        : account.name;

                    return DropdownMenuItem<int>(
                      value: account.id,
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: isSaving
                      ? null
                      : (value) {
                          if (value == null) return;

                          setState(() {
                            toAccountId = value;
                          });
                        },
                ),

                const SizedBox(height: 24),

                // TRANSFER AMOUNT

                TextField(
                  controller: amountController,
                  enabled: !isSaving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: amountLabel,
                    hintText: 'e.g. 1000 or 1250.50',
                    prefixText: '৳ ',
                    prefixIcon: const Icon(Icons.payments_outlined),
                    border: const OutlineInputBorder(),
                  ),
                ),

                // CREDIT CARD FUND TRANSFER FEES AND INTEREST

                if (transferType == 'cashAdvance') ...[
                  const SizedBox(height: 18),

                  TextField(
                    controller: feeController,
                    enabled: !isSaving,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Fund transfer fee (optional)',
                      hintText: 'Enter 0 if there is no fee',
                      prefixText: '৳ ',
                      prefixIcon: Icon(Icons.receipt_long_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 18),

                  TextField(
                    controller: interestController,
                    enabled: !isSaving,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Interest charged now (optional)',
                      hintText: 'Enter 0 if no interest is charged now',
                      prefixText: '৳ ',
                      prefixIcon: Icon(Icons.percent),
                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 12),

                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: primary.withOpacity(0.09),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'The fund transfer amount will be deposited into '
                      'your selected account. Any fee and interest entered '
                      'here will automatically be recorded as expenses '
                      'and added to your credit card outstanding.',
                      style: TextStyle(
                        color: darkText,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 18),

                // DATE

                OutlinedButton.icon(
                  onPressed: isSaving ? null : selectDate,
                  icon: const Icon(Icons.calendar_month),
                  label: Text(
                    'Date: ${formatDate(selectedDate)}',
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      vertical: 15,
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // NOTE

                TextField(
                  controller: noteController,
                  enabled: !isSaving,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    hintText: 'Add a note',
                    prefixIcon: Icon(Icons.notes),
                    border: OutlineInputBorder(),
                  ),
                ),

                const SizedBox(height: 30),

                // SAVE

                SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: isSaving ? null : saveTransfer,
                    icon: isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            transferType == 'cardBillPayment'
                                ? Icons.credit_score
                                : Icons.swap_horiz,
                          ),
                    label: Text(
                      isSaving ? 'Saving...' : saveButtonLabel,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: primary,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTransferTypeSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Transfer type',
          style: TextStyle(
            color: darkText,
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: transferType,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.swap_horiz),
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(
              value: 'regular',
              child: Text('Regular Transfer'),
            ),
            DropdownMenuItem(
              value: 'cashAdvance',
              child: Text('Credit Card Fund Transfer'),
            ),
            DropdownMenuItem(
              value: 'cardBillPayment',
              child: Text('Credit Card Bill Payment'),
            ),
          ],
          onChanged: isSaving
              ? null
              : (value) {
                  if (value == null) return;

                  setState(() {
                    transferType = value;
                    fromAccountId = null;
                    toAccountId = null;
                  });
                },
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    String message;

    switch (transferType) {
      case 'cashAdvance':
        message =
            'You need at least one credit card and one regular account '
            'to make a credit card fund transfer.\n\n'
            'Please add the required accounts first.';
        break;

      case 'cardBillPayment':
        message =
            'You need at least one regular account and one credit card '
            'to make a bill payment.\n\n'
            'Please add the required accounts first.';
        break;

      default:
        message =
            'You need at least two regular accounts to make a transfer.\n\n'
            'Please add another regular account first.';
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 16,
            color: darkText,
            height: 1.5,
          ),
        ),
      ),
    );
  }
}
