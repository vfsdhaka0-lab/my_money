
// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

import '../../shared/database_instance.dart';
import '../../core/database/app_database.dart';
import '../../core/notifications/notification_service.dart';

class CreditCardDueDatesPage extends StatefulWidget {
  final Account account;

  const CreditCardDueDatesPage({
    super.key,
    required this.account,
  });

  @override
  State<CreditCardDueDatesPage> createState() =>
      _CreditCardDueDatesPageState();
}

class _CreditCardDueDatesPageState
    extends State<CreditCardDueDatesPage> {
  static const Color primary = Color(0xFF4FA38D);
  static const Color background = Color(0xFFF8F9F2);
  static const Color darkText = Color(0xFF414331);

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

  String _formatDate(DateTime? date) {
    if (date == null) return 'Not set';

    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');

    return '$day/$month/${date.year}';
  }

  Future<DateTime?> _pickDate({
    required BuildContext context,
    required DateTime initialDate,
  }) {
    return showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: primary,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: darkText,
            ),
          ),
          child: child!,
        );
      },
    );
  }

  Future<void> _showDueDateEditor({
    required Account card,
    CreditCardDueDate? existing,
  }) async {
    final now = DateTime.now();

    final scaffoldMessenger = ScaffoldMessenger.of(context);

    DateTime selectedCycle = existing == null
        ? DateTime(now.year, now.month, 1)
        : DateTime(existing.year, existing.month, 1);

    DateTime? billingDate = existing?.billingDate;

    DateTime paymentDueDate =
        existing?.paymentDueDate ?? now;

    bool remind7DaysBefore =
        existing?.remind7DaysBefore ?? true;

    bool remind3DaysBefore =
        existing?.remind3DaysBefore ?? true;

    bool remindOnDueDate =
        existing?.remindOnDueDate ?? true;

    bool saving = false;

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> chooseCycle() async {
              final picked = await _pickDate(
                context: context,
                initialDate: selectedCycle,
              );

              if (picked != null) {
                setDialogState(() {
                  selectedCycle =
                      DateTime(picked.year, picked.month, 1);
                });
              }
            }

            Future<void> chooseBillingDate() async {
              final picked = await _pickDate(
                context: context,
                initialDate: billingDate ?? now,
              );

              if (picked != null) {
                setDialogState(() {
                  billingDate = picked;
                });
              }
            }

            Future<void> choosePaymentDueDate() async {
              final picked = await _pickDate(
                context: context,
                initialDate: paymentDueDate,
              );

              if (picked != null) {
                setDialogState(() {
                  paymentDueDate = picked;
                });
              }
            }

            Future<void> save() async {
              if (saving) return;

              setDialogState(() {
                saving = true;
              });

              try {
                // First save the billing cycle in the database.
                final recordId =
                    await database.saveCreditCardDueDate(
                  accountId: card.id,
                  year: selectedCycle.year,
                  month: selectedCycle.month,
                  billingDate: billingDate,
                  paymentDueDate: paymentDueDate,
                  remind7DaysBefore: remind7DaysBefore,
                  remind3DaysBefore: remind3DaysBefore,
                  remindOnDueDate: remindOnDueDate,
                );

                String? reminderMessage;

                try {
                  final hasEnabledReminders =
                      remind7DaysBefore ||
                      remind3DaysBefore ||
                      remindOnDueDate;

                  // Ask permission only when reminders are enabled.
                  if (hasEnabledReminders) {
                    final permissionGranted =
                        await NotificationService.instance
                            .requestPermission();

                    if (!permissionGranted) {
                      reminderMessage =
                          ' Notifications are not permitted. '
                          'You can enable them in Android settings.';
                    }
                  }

                  // Schedule or update reminders.
                  // This also cancels old reminders when all
                  // reminder preferences are disabled.
                  await NotificationService.instance
                      .scheduleDueDateRecord(
                    recordId: recordId,
                    cardName: card.name,
                    dueDate: paymentDueDate,
                    remind7DaysBefore: remind7DaysBefore,
                    remind3DaysBefore: remind3DaysBefore,
                    remindOnDueDate: remindOnDueDate,
                  );
                } catch (e) {
                  reminderMessage =
                      ' The billing cycle was saved, but '
                      'notifications could not be scheduled.';
                }

                if (!dialogContext.mounted) return;

                Navigator.pop(dialogContext);

                if (!mounted) return;

                scaffoldMessenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      reminderMessage == null
                          ? 'Credit card due date saved successfully.'
                          : 'Due date saved.$reminderMessage',
                    ),
                    backgroundColor: reminderMessage == null
                        ? primary
                        : Colors.orange.shade800,
                    duration: const Duration(seconds: 5),
                  ),
                );
              } catch (e) {
                if (dialogContext.mounted) {
                  setDialogState(() {
                    saving = false;
                  });
                }

                if (!mounted) return;

                scaffoldMessenger.showSnackBar(
                  SnackBar(
                    content: Text('Could not save: $e'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            }

            return AlertDialog(
              title: Text(
                existing == null
                    ? 'Add Due Date'
                    : 'Edit Due Date',
                style: const TextStyle(
                  color: darkText,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.name,
                      style: const TextStyle(
                        color: primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Billing Cycle',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: chooseCycle,
                      icon: const Icon(Icons.calendar_month),
                      label: Text(
                        '${_monthName(selectedCycle.month)} '
                        '${selectedCycle.year}',
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: primary,
                        minimumSize: const Size(
                          double.infinity,
                          48,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Billing Date (Optional)',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: chooseBillingDate,
                      icon: const Icon(Icons.receipt_long),
                      label: Text(_formatDate(billingDate)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: darkText,
                        minimumSize: const Size(
                          double.infinity,
                          48,
                        ),
                      ),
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
                    const SizedBox(height: 12),
                    const Text(
                      'Payment Due Date',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: choosePaymentDueDate,
                      icon: const Icon(Icons.event_available),
                      label: Text(
                        _formatDate(paymentDueDate),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: primary,
                        minimumSize: const Size(
                          double.infinity,
                          48,
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Text(
                      'Reminder Preferences',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: primary,
                      title: const Text('7 days before'),
                      value: remind7DaysBefore,
                      onChanged: (value) {
                        setDialogState(() {
                          remind7DaysBefore = value ?? false;
                        });
                      },
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: primary,
                      title: const Text('3 days before'),
                      value: remind3DaysBefore,
                      onChanged: (value) {
                        setDialogState(() {
                          remind3DaysBefore = value ?? false;
                        });
                      },
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: primary,
                      title: const Text('On payment due date'),
                      value: remindOnDueDate,
                      onChanged: (value) {
                        setDialogState(() {
                          remindOnDueDate = value ?? false;
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Enabled reminders are scheduled for '
                      '9:00 AM on your device.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: saving ? null : save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: Colors.white,
                  ),
                  child: saving
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _deleteDueDate(
    CreditCardDueDate item,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Due Date?'),
        content: Text(
          'Delete the ${_monthName(item.month)} '
          '${item.year} due-date record?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      // Cancel scheduled notifications before deleting the record.
      await NotificationService.instance
          .cancelDueDateReminders(item.id);

      await database.deleteCreditCardDueDate(item.id);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Due-date record deleted.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not delete: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Widget _dateInfo({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(
            icon,
            color: primary,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.grey,
                fontSize: 13,
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: darkText,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _dueDateCard(
    Account card,
    CreditCardDueDate item,
  ) {
    return Card(
      elevation: 1,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.calendar_month,
                  color: primary,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    '${_monthName(item.month)} ${item.year}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: darkText,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Edit',
                  onPressed: () {
                    _showDueDateEditor(
                      card: card,
                      existing: item,
                    );
                  },
                  icon: const Icon(
                    Icons.edit_outlined,
                    color: primary,
                  ),
                ),
                IconButton(
                  tooltip: 'Delete',
                  onPressed: () => _deleteDueDate(item),
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Colors.red,
                  ),
                ),
              ],
            ),
            const Divider(),
            _dateInfo(
              icon: Icons.receipt_long,
              title: 'Billing Date',
              value: _formatDate(item.billingDate),
            ),
            _dateInfo(
              icon: Icons.event_available,
              title: 'Payment Due Date',
              value: _formatDate(item.paymentDueDate),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                if (item.remind7DaysBefore)
                  _reminderChip('7 days before'),
                if (item.remind3DaysBefore)
                  _reminderChip('3 days before'),
                if (item.remindOnDueDate)
                  _reminderChip('On due date'),
                if (!item.remind7DaysBefore &&
                    !item.remind3DaysBefore &&
                    !item.remindOnDueDate)
                  _reminderChip('No reminders selected'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _reminderChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: primary.withOpacity(0.10),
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

  Widget _buildSelectedCardContent(Account card) {
    return StreamBuilder<List<CreditCardDueDate>>(
      stream: database.watchCreditCardDueDates(card.id),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Could not load due dates.'),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(30),
              child: CircularProgressIndicator(
                color: primary,
              ),
            ),
          );
        }

        final records = snapshot.data ?? [];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  _showDueDateEditor(card: card);
                },
                icon: const Icon(Icons.add),
                label: const Text('Add Billing Cycle'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'Saved Billing Cycles',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: darkText,
              ),
            ),
            const SizedBox(height: 12),
            if (records.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Column(
                  children: [
                    Icon(
                      Icons.event_note,
                      size: 42,
                      color: Colors.grey,
                    ),
                    SizedBox(height: 12),
                    Text(
                      'No billing cycles saved yet.',
                      style: TextStyle(
                        color: Colors.grey,
                      ),
                    ),
                    SizedBox(height: 5),
                    Text(
                      'Tap Add Billing Cycle to get started.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.grey,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              )
            else
              ...records.map(
                (item) => _dueDateCard(card, item),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.account;

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        centerTitle: true,
        title: const Text(
          'Due Dates & Reminders',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w600,
          ),
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            bottom: Radius.circular(30),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: primary.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.credit_card,
                    color: primary,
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
                          fontWeight: FontWeight.bold,
                          color: darkText,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        card.bankName ?? 'Credit Card',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _buildSelectedCardContent(card),
        ],
      ),
    );
  }
}
