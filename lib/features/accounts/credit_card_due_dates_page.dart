
 // ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

import '../../shared/database_instance.dart';
import '../../core/database/app_database.dart';

class CreditCardDueDatesPage extends StatelessWidget {
  const CreditCardDueDatesPage({super.key});

  static const Color primary = Color(0xFF4FA38D);
  static const Color accent = Color(0xFFFFB900);
  static const Color background = Color(0xFFF8F9F2);
  static const Color darkText = Color(0xFF414331);

  String _formatDate(DateTime? date) {
    if (date == null) return 'Not set';

    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');

    return '$day/$month/${date.year}';
  }

  String _monthName(int month) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];

    return months[month - 1];
  }

  Future<void> _showDueDateDialog(
    BuildContext context,
    Account card, {
    CreditCardDueDate? existing,
  }) async {
    DateTime cycleDate = existing == null
        ? DateTime.now()
        : DateTime(existing.year, existing.month, 1);

    DateTime? billingDate = existing?.billingDate;
    DateTime? paymentDueDate = existing?.paymentDueDate;

    bool remind7Days = existing?.remind7DaysBefore ?? true;
    bool remind3Days = existing?.remind3DaysBefore ?? true;
    bool remindOnDueDate = existing?.remindOnDueDate ?? true;

    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> chooseCycle() async {
              final selected = await showDatePicker(
                context: dialogContext,
                initialDate: cycleDate,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
                helpText: 'Choose a date in the billing month',
              );

              if (selected != null) {
                setDialogState(() {
                  cycleDate = selected;
                });
              }
            }

            Future<void> chooseBillingDate() async {
              final selected = await showDatePicker(
                context: dialogContext,
                initialDate: billingDate ?? cycleDate,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
                helpText: 'Select billing date',
              );

              if (selected != null) {
                setDialogState(() {
                  billingDate = selected;
                });
              }
            }

            Future<void> choosePaymentDueDate() async {
              final selected = await showDatePicker(
                context: dialogContext,
                initialDate: paymentDueDate ?? cycleDate,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
                helpText: 'Select payment due date',
              );

              if (selected != null) {
                setDialogState(() {
                  paymentDueDate = selected;
                });
              }
            }

            return AlertDialog(
              title: Text(
                existing == null
                    ? 'Add Billing Cycle'
                    : 'Edit Billing Cycle',
                style: const TextStyle(
                  color: darkText,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        card.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: primary,
                        ),
                      ),
                      const SizedBox(height: 18),

                      const Text(
                        'Billing month',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        onPressed: chooseCycle,
                        icon: const Icon(Icons.calendar_month),
                        label: Text(
                          '${_monthName(cycleDate.month)} ${cycleDate.year}',
                        ),
                      ),

                      const SizedBox(height: 14),

                      const Text(
                        'Billing date (optional)',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        onPressed: chooseBillingDate,
                        icon: const Icon(Icons.event),
                        label: Text(_formatDate(billingDate)),
                      ),
                      if (billingDate != null)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () {
                              setDialogState(() {
                                billingDate = null;
                              });
                            },
                            child: const Text('Clear billing date'),
                          ),
                        ),

                      const SizedBox(height: 8),

                      const Text(
                        'Payment due date',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        onPressed: choosePaymentDueDate,
                        icon: const Icon(Icons.payment),
                        label: Text(
                          paymentDueDate == null
                              ? 'Select payment due date'
                              : _formatDate(paymentDueDate),
                        ),
                      ),

                      const SizedBox(height: 18),
                      const Divider(),
                      const Text(
                        'Reminder preferences',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: darkText,
                        ),
                      ),

                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('7 days before'),
                        value: remind7Days,
                        activeColor: primary,
                        onChanged: (value) {
                          setDialogState(() {
                            remind7Days = value ?? false;
                          });
                        },
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('3 days before'),
                        value: remind3Days,
                        activeColor: primary,
                        onChanged: (value) {
                          setDialogState(() {
                            remind3Days = value ?? false;
                          });
                        },
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('On due date'),
                        value: remindOnDueDate,
                        activeColor: primary,
                        onChanged: (value) {
                          setDialogState(() {
                            remindOnDueDate = value ?? false;
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    if (paymentDueDate == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Please select a payment due date.'),
                        ),
                      );
                      return;
                    }

                    if (billingDate != null &&
                        (billingDate!.year != cycleDate.year ||
                            billingDate!.month != cycleDate.month)) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Billing date must be in the selected billing month.',
                          ),
                        ),
                      );
                      return;
                    }

                    if (paymentDueDate!.isBefore(cycleDate) &&
                        paymentDueDate!.year == cycleDate.year &&
                        paymentDueDate!.month == cycleDate.month) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Please check the payment due date.',
                          ),
                        ),
                      );
                      return;
                    }

                    try {
                      await database.saveCreditCardDueDate(
                        accountId: card.id,
                        year: cycleDate.year,
                        month: cycleDate.month,
                        billingDate: billingDate,
                        paymentDueDate: paymentDueDate!,
                        remind7DaysBefore: remind7Days,
                        remind3DaysBefore: remind3Days,
                        remindOnDueDate: remindOnDueDate,
                      );

                      if (!dialogContext.mounted) return;

                      Navigator.pop(dialogContext);

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            existing == null
                                ? 'Billing cycle saved successfully.'
                                : 'Billing cycle updated successfully.',
                          ),
                        ),
                      );
                    } catch (e) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Could not save billing cycle: $e'),
                        ),
                      );
                    }
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _deleteDueDate(
    BuildContext context,
    CreditCardDueDate record,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Billing Cycle?'),
        content: Text(
          'Delete ${_monthName(record.month)} ${record.year} billing information?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await database.deleteCreditCardDueDate(record.id);

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Billing cycle deleted successfully.'),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete billing cycle: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: const Text(
          'Credit Card Due Dates',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            bottom: Radius.circular(25),
          ),
        ),
      ),
      body: StreamBuilder<List<Account>>(
        stream: database.watchCreditCards(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return const Center(
              child: Text('Could not load credit cards.'),
            );
          }

          final cards = snapshot.data ?? [];

          if (cards.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No credit cards found.\nAdd a credit card first.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: darkText,
                    fontSize: 16,
                  ),
                ),
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Manage monthly billing cycles for each credit card.',
                style: TextStyle(
                  color: darkText,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 14),

              ...cards.map((card) {
                return Card(
                  margin: const EdgeInsets.only(bottom: 14),
                  elevation: 2,
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: ExpansionTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFFE5F2ED),
                      child: Icon(
                        Icons.credit_card,
                        color: primary,
                      ),
                    ),
                    title: Text(
                      card.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: darkText,
                      ),
                    ),
                    subtitle: Text(
                      card.bankName ?? 'Credit Card',
                      style: const TextStyle(color: Colors.grey),
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(
                      12,
                      0,
                      12,
                      12,
                    ),
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primary,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => _showDueDateDialog(
                            context,
                            card,
                          ),
                          icon: const Icon(Icons.add),
                          label: const Text('Add Billing Cycle'),
                        ),
                      ),
                      const SizedBox(height: 8),

                      StreamBuilder<List<CreditCardDueDate>>(
                        stream: database.watchCreditCardDueDates(card.id),
                        builder: (context, dueSnapshot) {
                          if (dueSnapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(
                                child: CircularProgressIndicator(),
                              ),
                            );
                          }

                          if (dueSnapshot.hasError) {
                            return const Padding(
                              padding: EdgeInsets.all(12),
                              child: Text(
                                'Could not load billing cycles.',
                              ),
                            );
                          }

                          final records = dueSnapshot.data ?? [];

                          if (records.isEmpty) {
                            return const Padding(
                              padding: EdgeInsets.all(16),
                              child: Text(
                                'No billing cycles saved yet.',
                                style: TextStyle(color: Colors.grey),
                              ),
                            );
                          }

                          return Column(
                            children: records.map((record) {
                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: background,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: Colors.grey.shade200,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${_monthName(record.month)} ${record.year}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                              color: darkText,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Edit',
                                          visualDensity:
                                              VisualDensity.compact,
                                          onPressed: () =>
                                              _showDueDateDialog(
                                            context,
                                            card,
                                            existing: record,
                                          ),
                                          icon: const Icon(
                                            Icons.edit,
                                            color: primary,
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Delete',
                                          visualDensity:
                                              VisualDensity.compact,
                                          onPressed: () => _deleteDueDate(
                                            context,
                                            record,
                                          ),
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            color: Colors.red,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    _dateRow(
                                      'Billing date',
                                      _formatDate(record.billingDate),
                                    ),
                                    const SizedBox(height: 5),
                                    _dateRow(
                                      'Payment due',
                                      _formatDate(record.paymentDueDate),
                                      valueColor: Colors.red.shade700,
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 5,
                                      children: [
                                        if (record.remind7DaysBefore)
                                          _reminderChip('7 days before'),
                                        if (record.remind3DaysBefore)
                                          _reminderChip('3 days before'),
                                        if (record.remindOnDueDate)
                                          _reminderChip('On due date'),
                                        if (!record.remind7DaysBefore &&
                                            !record.remind3DaysBefore &&
                                            !record.remindOnDueDate)
                                          const Text(
                                            'No reminders selected',
                                            style: TextStyle(
                                              color: Colors.grey,
                                              fontSize: 12,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          );
                        },
                      ),
                    ],
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }

  Widget _dateRow(
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 105,
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.grey,
              fontSize: 13,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              color: valueColor ?? darkText,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }

  Widget _reminderChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFE5F2ED),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: primary,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
