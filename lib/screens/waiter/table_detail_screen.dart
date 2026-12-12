import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/bill.dart';
import '../../models/restaurant_table.dart';
import '../../models/table_status.dart';
import '../../providers/bill_provider.dart';
import '../../providers/table_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common/app_card.dart';
import 'bill_screen.dart';

class TableDetailScreen extends StatefulWidget {
  const TableDetailScreen({super.key, required this.table});
  final RestaurantTable table;

  @override
  State<TableDetailScreen> createState() => _TableDetailScreenState();
}

class _TableDetailScreenState extends State<TableDetailScreen> {
  BillProvider? _billProvider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _billProvider = context.read<BillProvider>();
      _billProvider!.loadTableBills(widget.table.id);
    });
  }

  Future<void> _createBill() async {
    final provider = context.read<BillProvider>();
    final bill = await provider.createBill(widget.table.id);
    if (!mounted) return;
    if (bill != null) {
      unawaited(context.read<TableProvider>().load());
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => BillScreen(
            billId: bill.id,
            tableNumber: widget.table.tableNumber,
          ),
        ),
      );
      if (mounted) unawaited(provider.loadTableBills(widget.table.id));
    } else {
      _showError(provider.errorMessage);
    }
  }

  Future<void> _openBill(Bill bill) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            BillScreen(billId: bill.id, tableNumber: widget.table.tableNumber),
      ),
    );
    if (!mounted) return;
    unawaited(context.read<BillProvider>().loadTableBills(widget.table.id));
    unawaited(context.read<TableProvider>().load());
  }

  Future<void> _confirmDeleteBill(Bill bill) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete empty bill?'),
        content: Text('Bill #${bill.id} is empty. Delete it?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final provider = context.read<BillProvider>();
    final deleted = await provider.deleteEmptyBill(bill.id);
    if (!mounted) return;
    if (deleted) {
      await context.read<TableProvider>().load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Empty bill deleted.')));
    } else {
      _showError(provider.errorMessage);
    }
  }

  Future<void> _releaseTable() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Release table?'),
        content: Text('Release table ${widget.table.tableNumber}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Release'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final provider = context.read<TableProvider>();
    final released = await provider.releaseTable(widget.table.id);
    if (!mounted) return;
    if (released) {
      await context.read<BillProvider>().loadTableBills(widget.table.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Table released.')));
    } else {
      _showError(provider.errorMessage);
    }
  }

  void _showError(String? message) {
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back),
      ),
      title: Text('Table ${widget.table.tableNumber}'),
    ),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Consumer<TableProvider>(
              builder: (context, tables, _) {
                final matches = tables.tables.where(
                  (item) => item.id == widget.table.id,
                );
                final liveTable = matches.isEmpty
                    ? widget.table
                    : matches.first;
                final color = switch (liveTable.status) {
                  TableStatus.free => AppColors.free,
                  TableStatus.occupied => AppColors.occupied,
                  TableStatus.paid => AppColors.paid,
                };
                return Row(
                  children: [
                    Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Text(
                      liveTable.status.label,
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Bills',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: () => context.read<BillProvider>().loadTableBills(
                    widget.table.id,
                  ),
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Consumer<BillProvider>(
                builder: (context, bills, _) {
                  if (bills.isLoading && bills.tableBills.isEmpty) {
                    return const LoadingView(label: 'Loading bills...');
                  }
                  if (bills.errorMessage != null && bills.tableBills.isEmpty) {
                    return ErrorView(
                      message: bills.errorMessage!,
                      onRetry: () => bills.loadTableBills(widget.table.id),
                    );
                  }
                  if (bills.tableBills.isEmpty) {
                    return const EmptyView(
                      title: 'No bills yet',
                      subtitle: 'Create a bill to start a new order.',
                    );
                  }
                  return Column(
                    children: [
                      if (bills.errorMessage != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            bills.errorMessage!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      Expanded(
                        child: ListView.separated(
                          itemCount: bills.tableBills.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) => _BillTile(
                            bill: bills.tableBills[index],
                            onTap: () => _openBill(bills.tableBills[index]),
                            onDelete:
                                !bills.isMutating &&
                                    bills.tableBills[index].isOpen &&
                                    bills.tableBills[index].items.isEmpty
                                ? () => _confirmDeleteBill(
                                    bills.tableBills[index],
                                  )
                                : null,
                          ),
                        ),
                      ),
                      if (bills.isLoading) const LinearProgressIndicator(),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Consumer<BillProvider>(
              builder: (context, bills, _) => SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: bills.isCreating ? null : _createBill,
                  icon: bills.isCreating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add),
                  label: const Text('Create bill'),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Consumer2<TableProvider, BillProvider>(
              builder: (context, tables, bills, _) {
                final matches = tables.tables.where(
                  (item) => item.id == widget.table.id,
                );
                final liveTable = matches.isEmpty
                    ? widget.table
                    : matches.first;
                if (liveTable.status == TableStatus.free) {
                  return const SizedBox.shrink();
                }
                final canRelease =
                    !tables.isReleasing &&
                    !bills.isLoading &&
                    bills.hasLoadedBillsFor(widget.table.id) &&
                    bills.errorMessage == null &&
                    bills.tableBills.every(
                      (bill) =>
                          bill.status == 'paid' || bill.status == 'cancelled',
                    );
                return SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: canRelease ? _releaseTable : null,
                    icon: tables.isReleasing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.event_seat_outlined),
                    label: const Text('Release table'),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _BillTile extends StatelessWidget {
  const _BillTile({required this.bill, required this.onTap, this.onDelete});
  final Bill bill;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final color = switch (bill.status) {
      'open' => AppColors.occupied,
      'paid' => AppColors.paid,
      _ => AppColors.secondaryText,
    };
    final label = switch (bill.status) {
      'open' => 'Open',
      'paid' => 'Paid',
      _ => bill.status,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      Container(
                        width: 4,
                        height: 54,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Bill #${bill.id}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _formatDate(bill.createdAt),
                              style: const TextStyle(
                                color: AppColors.secondaryText,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            label,
                            style: TextStyle(
                              color: color,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            bill.total.toStringAsFixed(2),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),
            ),
            if (onDelete != null)
              IconButton(
                tooltip: 'Delete empty bill',
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
      ),
    );
  }
}

String _formatDate(DateTime value) {
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(local.day)}.${two(local.month)}.${local.year}  ${two(local.hour)}:${two(local.minute)}';
}
