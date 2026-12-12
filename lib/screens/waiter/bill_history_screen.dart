import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/bill.dart';
import '../../providers/bill_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common/app_card.dart';
import 'bill_screen.dart';

class BillHistoryScreen extends StatefulWidget {
  const BillHistoryScreen({super.key});

  @override
  State<BillHistoryScreen> createState() => _BillHistoryScreenState();
}

class _BillHistoryScreenState extends State<BillHistoryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<BillProvider>().loadHistory(force: true);
    });
  }

  Future<void> _openBill(Bill bill) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BillScreen(
          billId: bill.id,
          tableNumber: bill.tableNumber ?? bill.tableId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('История чеков'),
      actions: [
        IconButton(
          tooltip: 'Обновить',
          onPressed: () => context.read<BillProvider>().loadHistory(force: true),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: Consumer<BillProvider>(
        builder: (context, provider, _) {
          if (provider.isLoadingHistory && provider.historyBills.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (provider.historyError != null && provider.historyBills.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(provider.historyError!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => provider.loadHistory(force: true),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            );
          }
          if (provider.historyBills.isEmpty) {
            return const Center(
              child: AppCard(
                child: Text('Оплаченные чеки появятся здесь.'),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () => provider.loadHistory(force: true),
            color: AppColors.accent,
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: provider.historyBills.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final bill = provider.historyBills[index];
                return Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.receipt_long,
                      color: AppColors.paid,
                    ),
                    title: Text(
                      'Стол ${bill.tableNumber ?? bill.tableId} · Чек #${bill.id}',
                    ),
                    subtitle: Text(_paidDate(bill)),
                    trailing: Text(
                      '${bill.total.toStringAsFixed(2)} €',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    onTap: () => _openBill(bill),
                  ),
                );
              },
            ),
          );
        },
      ),
    ),
  );

  String _paidDate(Bill bill) {
    final date = (bill.paidAt ?? bill.createdAt).toLocal();
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    return 'Оплачен ${twoDigits(date.day)}.${twoDigits(date.month)}.${date.year} '
        '${twoDigits(date.hour)}:${twoDigits(date.minute)}';
  }
}
