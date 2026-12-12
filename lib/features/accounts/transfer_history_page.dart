// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

import '../../core/database/app_database.dart';
import '../../core/utils/money_formatter.dart';
import '../../shared/database_instance.dart';

class TransferHistoryPage extends StatelessWidget {
  const TransferHistoryPage({super.key});

  static const Color primary = Color(0xFF4FA38D);
  static const Color background = Color(0xFFF8F9F2);
  static const Color darkText = Color(0xFF414331);

  String formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  String getTransferTitle(Transfer transfer) {
    switch (transfer.transferType) {
      case 'cashAdvance':
        return 'Credit Card Cash Advance';
      case 'cardBillPayment':
        return 'Credit Card Bill Payment';
      default:
        return 'Account Transfer';
    }
  }

  IconData getTransferIcon(Transfer transfer) {
    switch (transfer.transferType) {
      case 'cashAdvance':
        return Icons.credit_card;
      case 'cardBillPayment':
        return Icons.credit_score;
      default:
        return Icons.swap_horiz;
    }
  }

  Color getTransferColor(Transfer transfer) {
    switch (transfer.transferType) {
      case 'cashAdvance':
        return Colors.orange.shade700;
      case 'cardBillPayment':
        return Colors.blue.shade700;
      default:
        return primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: const Text('Transfer History'),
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

          final accounts = accountSnapshot.data!;

          final accountNames = {
            for (final account in accounts)
              account.id: account.accountType == 'creditCard'
                  ? '${account.name} (${account.bankName ?? 'Credit Card'})'
                  : account.name,
          };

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

              if (transfers.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.swap_horiz,
                          size: 64,
                          color: Colors.black26,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'No transfers yet.',
                          style: TextStyle(
                            fontSize: 17,
                            color: darkText,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Your account transfers will appear here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                itemCount: transfers.length,
                itemBuilder: (context, index) {
                  final transfer = transfers[index];

                  final fromName =
                      accountNames[transfer.fromAccountId] ??
                          'Unknown account';

                  final toName =
                      accountNames[transfer.toAccountId] ??
                          'Unknown account';

                  final color = getTransferColor(transfer);

                  final isCashAdvance =
                      transfer.transferType == 'cashAdvance';

                  final isBillPayment =
                      transfer.transferType == 'cardBillPayment';

                  final totalCardDebtIncrease =
                      transfer.amountPaisa +
                      transfer.cashAdvanceFeePaisa +
                      transfer.interestPaisa;

                  return Card(
                    color: Colors.white,
                    elevation: 2,
                    margin: const EdgeInsets.symmetric(
                      vertical: 6,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(15),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // HEADER

                          Row(
                            children: [
                              Container(
                                width: 43,
                                height: 43,
                                decoration: BoxDecoration(
                                  color: color.withOpacity(0.13),
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                child: Icon(
                                  getTransferIcon(transfer),
                                  color: color,
                                  size: 25,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      getTransferTitle(transfer),
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: darkText,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      formatDate(transfer.date),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Colors.black54,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                formatMoney(transfer.amountPaisa),
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: color,
                                ),
                              ),
                            ],
                          ),

                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 13),
                            child: Divider(height: 1),
                          ),

                          // FROM ACCOUNT

                          _detailRow(
                            icon: Icons.arrow_upward,
                            iconColor: Colors.redAccent,
                            label: 'From:',
                            value: fromName,
                          ),

                          const SizedBox(height: 9),

                          // TO ACCOUNT

                          _detailRow(
                            icon: Icons.arrow_downward,
                            iconColor: primary,
                            label: 'To:',
                            value: toName,
                          ),

                          // CASH ADVANCE DETAILS

                          if (isCashAdvance) ...[
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 13),
                              child: Divider(height: 1),
                            ),

                            const Text(
                              'Cash Advance Details',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: darkText,
                              ),
                            ),

                            const SizedBox(height: 12),

                            _amountRow(
                              'Cash received',
                              transfer.amountPaisa,
                            ),

                            if (transfer.cashAdvanceFeePaisa > 0) ...[
                              const SizedBox(height: 8),
                              _amountRow(
                                'Cash advance fee',
                                transfer.cashAdvanceFeePaisa,
                                color: Colors.redAccent,
                              ),
                            ],

                            if (transfer.interestPaisa > 0) ...[
                              const SizedBox(height: 8),
                              _amountRow(
                                'Interest charged',
                                transfer.interestPaisa,
                                color: Colors.redAccent,
                              ),
                            ],

                            if (transfer.cashAdvanceFeePaisa > 0 ||
                                transfer.interestPaisa > 0) ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 10),
                                child: Divider(height: 1),
                              ),
                              _amountRow(
                                'Total added to card debt',
                                totalCardDebtIncrease,
                                color: Colors.deepOrange,
                                bold: true,
                              ),
                            ],
                          ],

                          // BILL PAYMENT DETAILS

                          if (isBillPayment) ...[
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 13),
                              child: Divider(height: 1),
                            ),
                            _amountRow(
                              'Credit card debt reduced',
                              transfer.amountPaisa,
                              color: primary,
                              bold: true,
                            ),
                          ],

                          // NOTE

                          if (transfer.note != null &&
                              transfer.note!.trim().isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(
                              'Note: ${transfer.note}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  static Widget _detailRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Icon(
          icon,
          color: iconColor,
          size: 19,
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(
            color: Colors.black54,
          ),
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w500,
              color: darkText,
            ),
          ),
        ),
      ],
    );
  }

  static Widget _amountRow(
    String label,
    int amountPaisa, {
    Color color = darkText,
    bool bold = false,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: bold ? darkText : Colors.black54,
              fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ),
        Text(
          formatMoney(amountPaisa),
          style: TextStyle(
            fontSize: 14,
            color: color,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}