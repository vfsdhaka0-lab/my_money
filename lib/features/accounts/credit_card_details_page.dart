
// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

import '../../core/database/app_database.dart';
import '../../shared/database_instance.dart';
import 'credit_card_due_dates_page.dart';
import 'new_transfer_page.dart';

class CreditCardDetailsPage extends StatefulWidget {
  final Account account;

  const CreditCardDetailsPage({
    super.key,
    required this.account,
  });

  @override
  State<CreditCardDetailsPage> createState() =>
      _CreditCardDetailsPageState();
}

class _CreditCardDetailsPageState
    extends State<CreditCardDetailsPage> {
  static const Color primary = Color(0xFF4FA38D);
  static const Color background = Color(0xFFF8F9F2);
  static const Color darkText = Color(0xFF414331);
  static const Color accent = Color(0xFFFFB900);

  late String? cardLastFour;
  late String? clientId;
  late int rewardPoints;

  bool _showBilledTransactions = false;

  @override
  void initState() {
    super.initState();
    cardLastFour = widget.account.cardLastFour;
    clientId = widget.account.clientId;
    rewardPoints = widget.account.rewardPoints;
  }

  String _money(int paisa) =>
      '৳${(paisa / 100).toStringAsFixed(2)}';

  String _date(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/'
      '${date.year}';

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  Future<void> _openCardSettings() async {
    final lastFourController =
        TextEditingController(text: cardLastFour ?? '');
    final clientIdController =
        TextEditingController(text: clientId ?? '');
    final rewardController =
        TextEditingController(text: rewardPoints.toString());

    final formKey = GlobalKey<FormState>();
    final scaffoldMessenger = ScaffoldMessenger.of(context);

    bool dialogIsSaving = false;

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text(
                'Card Settings',
                style: TextStyle(
                  color: darkText,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: lastFourController,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        decoration: const InputDecoration(
                          labelText: 'Last 4 digits',
                          hintText: '1234',
                          prefixIcon: Icon(Icons.credit_card),
                          border: OutlineInputBorder(),
                          counterText: '',
                        ),
                        validator: (value) {
                          final text = value?.trim() ?? '';

                          if (text.isEmpty) return null;

                          if (!RegExp(r'^\d{4}$').hasMatch(text)) {
                            return 'Enter exactly 4 digits.';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: clientIdController,
                        decoration: const InputDecoration(
                          labelText: 'Client ID',
                          prefixIcon: Icon(Icons.person_outline),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: rewardController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Membership Reward Points',
                          prefixIcon: Icon(Icons.stars_outlined),
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final points = int.tryParse(
                            value?.trim() ?? '',
                          );

                          if (points == null || points < 0) {
                            return 'Enter a valid non-negative number.';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Only the last four card digits are stored. '
                        'Your full card number is never saved.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: dialogIsSaving
                      ? null
                      : () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: dialogIsSaving
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) {
                            return;
                          }

                          final lastFour =
                              lastFourController.text.trim();
                          final newClientId =
                              clientIdController.text.trim();
                          final points = int.parse(
                            rewardController.text.trim(),
                          );

                          setDialogState(() {
                            dialogIsSaving = true;
                          });

                          try {
                            await database.updateCreditCardDetails(
                              accountId: widget.account.id,
                              cardLastFour: lastFour,
                              clientId: newClientId,
                              rewardPoints: points,
                            );

                            if (!dialogContext.mounted) return;

                            Navigator.pop(dialogContext, true);
                          } catch (e) {
                            if (!dialogContext.mounted) return;

                            setDialogState(() {
                              dialogIsSaving = false;
                            });

                            scaffoldMessenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Could not update card details: $e',
                                ),
                                backgroundColor: Colors.red,
                              ),
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: Colors.white,
                  ),
                  child: dialogIsSaving
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Save Changes'),
                ),
              ],
            );
          },
        );
      },
    );

    final savedLastFour = lastFourController.text.trim();
    final savedClientId = clientIdController.text.trim();
    final savedRewardPoints =
        int.tryParse(rewardController.text.trim()) ?? 0;

    lastFourController.dispose();
    clientIdController.dispose();
    rewardController.dispose();

    if (result == true && mounted) {
      setState(() {
        cardLastFour =
            savedLastFour.isEmpty ? null : savedLastFour;
        clientId =
            savedClientId.isEmpty ? null : savedClientId;
        rewardPoints = savedRewardPoints;
      });

      scaffoldMessenger.showSnackBar(
        const SnackBar(
          content: Text('Card details updated successfully.'),
          backgroundColor: primary,
        ),
      );
    }
  }

  Future<void> _makePayment() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const NewTransferPage(),
      ),
    );
  }

  Future<void> _openDueDates() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CreditCardDueDatesPage(
          account: widget.account,
        ),
      ),
    );
  }

  Widget _summaryCard({
    required String title,
    required String value,
    required IconData icon,
    Color? color,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color ?? primary, size: 22),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(
              color: Colors.grey,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: TextStyle(
              color: color ?? darkText,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  Widget _cardHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF367F70),
            Color(0xFF4FA38D),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: primary.withOpacity(0.20),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.credit_card,
                color: Colors.white,
                size: 30,
              ),
              const Spacer(),
              const Text(
                'CREDIT CARD',
                style: TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 25),
          Text(
            widget.account.name,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 21,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            widget.account.bankName ?? 'Credit Card',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 25),
          Text(
            cardLastFour == null || cardLastFour!.isEmpty
                ? '••••  ••••  ••••  ••••'
                : '••••  ••••  ••••  $cardLastFour',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              letterSpacing: 2,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'CARD DETAILS',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 10,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _accountSummary() {
    return FutureBuilder<List<int>>(
      future: Future.wait([
        database.getCreditCardOutstanding(widget.account.id),
        database.getAvailableCredit(widget.account.id),
      ]),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text(
            'Could not load card balance.',
            style: TextStyle(color: Colors.red),
          );
        }

        if (!snapshot.hasData) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(color: primary),
            ),
          );
        }

        final outstanding = snapshot.data![0];
        final available = snapshot.data![1];
        final limit = widget.account.creditLimitPaisa;

        final used = limit > 0
            ? (outstanding / limit).clamp(0.0, 1.0)
            : 0.0;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Credit Overview',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: darkText,
              ),
            ),
            const SizedBox(height: 13),
            Row(
              children: [
                Expanded(
                  child: _summaryCard(
                    title: 'Outstanding',
                    value: _money(outstanding),
                    icon: Icons.account_balance,
                    color: Colors.red.shade700,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _summaryCard(
                    title: 'Available Credit',
                    value: _money(available),
                    icon: Icons.account_balance_wallet,
                    color: primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _summaryCard(
              title: 'Credit Limit',
              value: _money(limit),
              icon: Icons.credit_score,
            ),
            const SizedBox(height: 15),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Credit Utilization',
                  style: TextStyle(
                    color: darkText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  limit > 0
                      ? '${(used * 100).toStringAsFixed(1)}%'
                      : 'Not available',
                  style: const TextStyle(
                    color: primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: used,
                minHeight: 10,
                backgroundColor: Colors.grey.shade200,
                color: used >= 0.8 ? Colors.orange : primary,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _cardInformation() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          _informationRow(
            icon: Icons.person_outline,
            title: 'Client ID',
            value: clientId == null || clientId!.isEmpty
                ? 'Not added'
                : clientId!,
          ),
          const Divider(height: 22),
          _informationRow(
            icon: Icons.stars_outlined,
            title: 'Reward Points',
            value: rewardPoints.toString(),
          ),
          const Divider(height: 22),
          _informationRow(
            icon: Icons.credit_card,
            title: 'Last Four Digits',
            value: cardLastFour == null || cardLastFour!.isEmpty
                ? 'Not added'
                : '•••• $cardLastFour',
          ),
        ],
      ),
    );
  }

  Widget _informationRow({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Row(
      children: [
        Icon(icon, color: primary, size: 21),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: Colors.grey,
              fontSize: 13,
            ),
          ),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(
              color: darkText,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      color: Colors.white,
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 11),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 7,
        ),
        leading: CircleAvatar(
          backgroundColor: primary.withOpacity(0.10),
          child: Icon(icon, color: primary),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: darkText,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(fontSize: 12),
        ),
        trailing: const Icon(
          Icons.arrow_forward_ios,
          size: 16,
          color: Colors.grey,
        ),
        onTap: onTap,
      ),
    );
  }

  Widget _transactionFilter() {
    return Row(
      children: [
        Expanded(
          child: _filterButton(
            title: 'Unbilled',
            selected: !_showBilledTransactions,
            onTap: () {
              setState(() {
                _showBilledTransactions = false;
              });
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _filterButton(
            title: 'Billed',
            selected: _showBilledTransactions,
            onTap: () {
              setState(() {
                _showBilledTransactions = true;
              });
            },
          ),
        ),
      ],
    );
  }

  Widget _filterButton({
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(30),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          color: selected ? primary : Colors.white,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: selected ? primary : Colors.grey.shade200,
          ),
        ),
        child: Center(
          child: Text(
            title,
            style: TextStyle(
              color: selected ? Colors.white : darkText,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
        ),
      ),
    );
  }

  Widget _transactionHistory() {
    return StreamBuilder<List<Transaction>>(
      stream: database.watchTransactions(),
      builder: (context, transactionSnapshot) {
        if (transactionSnapshot.hasError) {
          return const Center(
            child: Text('Could not load transactions.'),
          );
        }

        if (!transactionSnapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(color: primary),
          );
        }

        final transactions = transactionSnapshot.data!
            .where((item) => item.accountId == widget.account.id)
            .toList();

        return StreamBuilder<List<Transfer>>(
          stream: database.watchTransfers(),
          builder: (context, transferSnapshot) {
            if (transferSnapshot.hasError) {
              return const Center(
                child: Text('Could not load transfer history.'),
              );
            }

            if (!transferSnapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(color: primary),
              );
            }

            final transfers = transferSnapshot.data!
                .where(
                  (item) =>
                      (item.fromAccountId == widget.account.id ||
                          item.toAccountId == widget.account.id) &&
                      (item.transferType == 'cashAdvance' ||
                          item.transferType == 'cardBillPayment'),
                )
                .toList();

            return StreamBuilder<List<CreditCardDueDate>>(
              stream: database.watchCreditCardDueDates(
                widget.account.id,
              ),
              builder: (context, dueDateSnapshot) {
                if (dueDateSnapshot.hasError) {
                  return const Center(
                    child: Text('Could not load billing dates.'),
                  );
                }

                if (!dueDateSnapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(color: primary),
                  );
                }

                final today = _dateOnly(DateTime.now());

                // Find the most recent billing date that has
                // already arrived.
                final pastBillingDates = dueDateSnapshot.data!
                    .where((cycle) {
                      final billingDate = cycle.billingDate;

                      return billingDate != null &&
                          !_dateOnly(billingDate).isAfter(today);
                    })
                    .map((cycle) => _dateOnly(cycle.billingDate!))
                    .toList();

                pastBillingDates.sort(
                  (a, b) => b.compareTo(a),
                );

                final latestBillingDate =
                    pastBillingDates.isEmpty
                        ? null
                        : pastBillingDates.first;

                final entries = <_CardHistoryEntry>[
                  ...transactions.map(
                    (item) => _CardHistoryEntry(
                      date: item.date,
                      transaction: item,
                    ),
                  ),
                  ...transfers.map(
                    (item) => _CardHistoryEntry(
                      date: item.date,
                      transfer: item,
                    ),
                  ),
                ];

                entries.sort(
                  (a, b) => b.date.compareTo(a.date),
                );

                // Billed = on or before latest billing date.
                // Unbilled = after latest billing date.
                final filteredEntries = entries.where((entry) {
                  if (latestBillingDate == null) {
                    return !_showBilledTransactions;
                  }

                  final isBilled = !_dateOnly(entry.date)
                      .isAfter(latestBillingDate);

                  return _showBilledTransactions
                      ? isBilled
                      : !isBilled;
                }).toList();

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _transactionFilter(),
                    const SizedBox(height: 12),

                    if (latestBillingDate != null)
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: 12,
                          left: 4,
                        ),
                        child: Text(
                          'Latest billing date: '
                          '${_date(latestBillingDate)}',
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: 12,
                          left: 4,
                        ),
                        child: Text(
                          'No past billing date saved. '
                          'Add a billing date under Due Dates & Reminders.',
                          style: TextStyle(
                            color: Colors.orange.shade800,
                            fontSize: 12,
                          ),
                        ),
                      ),

                    if (filteredEntries.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 35,
                          horizontal: 12,
                        ),
                        child: Center(
                          child: Column(
                            children: [
                              Icon(
                                Icons.receipt_long_outlined,
                                size: 45,
                                color: Colors.grey.shade400,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _showBilledTransactions
                                    ? 'No billed transactions.'
                                    : 'No unbilled transactions.',
                                style: const TextStyle(
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics:
                            const NeverScrollableScrollPhysics(),
                        itemCount: filteredEntries.length,
                        separatorBuilder: (_, __) =>
                            const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final entry = filteredEntries[index];

                          if (entry.transaction != null) {
                            final item = entry.transaction!;
                            final isRefund =
                                item.type.toLowerCase() == 'income';

                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                backgroundColor: isRefund
                                    ? Colors.green.withOpacity(0.10)
                                    : Colors.red.withOpacity(0.10),
                                child: Icon(
                                  isRefund
                                      ? Icons.keyboard_return
                                      : Icons.shopping_bag_outlined,
                                  color: isRefund
                                      ? Colors.green
                                      : Colors.red,
                                ),
                              ),
                              title: Text(
                                item.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: darkText,
                                ),
                              ),
                              subtitle: Text(_date(item.date)),
                              trailing: Text(
                                '${isRefund ? '+' : '-'}'
                                '${_money(item.amountPaisa)}',
                                style: TextStyle(
                                  color: isRefund
                                      ? Colors.green
                                      : Colors.red,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            );
                          }

                          final item = entry.transfer!;
                          final isAdvance =
                              item.transferType == 'cashAdvance';

                          final title = isAdvance
                              ? 'Cash Advance'
                              : 'Credit Card Bill Payment';

                          // Cash advance fees and interest are
                          // displayed separately as a transaction.
                          final amount = item.amountPaisa;

                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              backgroundColor:
                                  primary.withOpacity(0.10),
                              child: Icon(
                                isAdvance
                                    ? Icons.arrow_downward
                                    : Icons.payment,
                                color: primary,
                              ),
                            ),
                            title: Text(
                              title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: darkText,
                              ),
                            ),
                            subtitle: Text(_date(item.date)),
                            trailing: Text(
                              '${isAdvance ? '+' : '-'}'
                              '${_money(amount)}',
                              style: TextStyle(
                                color: isAdvance
                                    ? Colors.red
                                    : primary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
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
  }

  Widget _detailsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _cardHeader(),
        const SizedBox(height: 22),
        _accountSummary(),
        const SizedBox(height: 22),
        const Text(
          'Card Information',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: darkText,
          ),
        ),
        const SizedBox(height: 12),
        _cardInformation(),
        const SizedBox(height: 22),
        const Text(
          'Card Actions',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: darkText,
          ),
        ),
        const SizedBox(height: 12),
        _actionButton(
          icon: Icons.payment,
          title: 'Make Payment',
          subtitle: 'Pay this credit card bill from an account',
          onTap: _makePayment,
        ),
        _actionButton(
          icon: Icons.calendar_month,
          title: 'Credit Card Due Dates & Reminders',
          subtitle: 'Manage billing cycles and due dates',
          onTap: _openDueDates,
        ),
        _actionButton(
          icon: Icons.settings_outlined,
          title: 'Card Settings',
          subtitle:
              'Edit last four digits, client ID and reward points',
          onTap: _openCardSettings,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: background,
        appBar: AppBar(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          centerTitle: true,
          title: const Text(
            'Credit Card Details',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w600,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Card Settings',
              onPressed: _openCardSettings,
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(
              bottom: Radius.circular(30),
            ),
          ),
          bottom: const TabBar(
            dividerColor: Colors.transparent,
            indicatorColor: accent,
            indicatorWeight: 3,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(
                icon: Icon(Icons.credit_card),
                text: 'Details',
              ),
              Tab(
                icon: Icon(Icons.receipt_long),
                text: 'Transactions',
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _detailsTab(),
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Card Transaction History',
                  style: TextStyle(
                    color: darkText,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                _transactionHistory(),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CardHistoryEntry {
  final DateTime date;
  final Transaction? transaction;
  final Transfer? transfer;

  const _CardHistoryEntry({
    required this.date,
    this.transaction,
    this.transfer,
  });
}
