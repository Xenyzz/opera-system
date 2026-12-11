import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/production_order.dart';
import '../models/user.dart';
import '../providers/auth_provider.dart';
import '../providers/production_provider.dart';
import '../theme/app_colors.dart';

class ProductionScreen extends StatefulWidget {
  const ProductionScreen({super.key, required this.user});
  final User user;

  @override
  State<ProductionScreen> createState() => _ProductionScreenState();
}

class _ProductionScreenState extends State<ProductionScreen> {
  ProductionProvider? _provider;
  bool _showHistory = false;
  int? _selectedOrderId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _provider = context.read<ProductionProvider>();
      _provider!.startPolling();
    });
  }

  @override
  void dispose() {
    _provider?.stopPolling();
    super.dispose();
  }

  Future<void> _toggleHistory() async {
    setState(() => _showHistory = !_showHistory);
    if (_showHistory) await context.read<ProductionProvider>().loadHistory();
  }

  Future<void> _refresh() async {
    final provider = context.read<ProductionProvider>();
    if (_showHistory) {
      await provider.loadHistory();
    } else {
      await provider.loadActiveOrders();
    }
  }

  Future<void> _setReady(
    ProductionOrder order,
    ProductionOrderItem item,
    bool ready,
  ) async {
    if (!ready && _showHistory) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Return item to active queue?'),
          content: Text('${item.name} will be marked as not ready.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Return to queue'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    final provider = context.read<ProductionProvider>();
    final success = await provider.setItemReady(
      orderId: order.id,
      itemId: item.id,
      isReady: ready,
    );
    if (!mounted) return;
    if (success && !ready && _showHistory) {
      setState(() => _showHistory = false);
      return;
    }
    if (success) return;
    final message = provider.errorMessage;
    if (message != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.user.role == 'kitchen' ? 'Kitchen' : 'Bar'),
      actions: [
        TextButton.icon(
          onPressed: _toggleHistory,
          icon: Icon(_showHistory ? Icons.receipt_long : Icons.history),
          label: Text(_showHistory ? 'Queue' : 'History'),
        ),
        IconButton(
          tooltip: 'Refresh',
          onPressed: _refresh,
          icon: const Icon(Icons.refresh),
        ),
        IconButton(
          tooltip: 'Log out',
          onPressed: () => context.read<AuthProvider>().logout(),
          icon: const Icon(Icons.logout),
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: SafeArea(
      top: false,
      child: Consumer<ProductionProvider>(
        builder: (context, provider, _) {
          final orders = _showHistory
              ? provider.history
              : provider.activeOrders;
          ProductionOrder? selected;
          for (final order in orders) {
            if (order.id == _selectedOrderId) {
              selected = order;
              break;
            }
          }
          selected ??= orders.isEmpty ? null : orders.first;
          final loading = _showHistory
              ? provider.isLoadingHistory
              : provider.isLoadingActive;

          return Column(
            children: [
              if (provider.errorMessage != null)
                MaterialBanner(
                  content: Text(provider.errorMessage!),
                  leading: const Icon(Icons.error_outline),
                  actions: [
                    TextButton(onPressed: _refresh, child: const Text('Retry')),
                  ],
                ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final queue = _OrderQueue(
                      orders: orders,
                      selectedOrderId: selected?.id,
                      isHistory: _showHistory,
                      isLoading: loading,
                      onSelect: (order) =>
                          setState(() => _selectedOrderId = order.id),
                    );
                    final details = selected == null
                        ? _EmptyDetails(isHistory: _showHistory)
                        : _OrderDetails(
                            key: ValueKey('${selected.id}:$_showHistory'),
                            order: selected,
                            isHistory: _showHistory,
                            isMutating: provider.isMutating,
                            onReadyChanged: _setReady,
                          );
                    if (constraints.maxWidth >= 760) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 4, child: queue),
                          const SizedBox(width: 12),
                          Expanded(flex: 6, child: details),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        Expanded(flex: 4, child: queue),
                        const SizedBox(height: 10),
                        Expanded(flex: 6, child: details),
                      ],
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _OrderQueue extends StatelessWidget {
  const _OrderQueue({
    required this.orders,
    required this.selectedOrderId,
    required this.isHistory,
    required this.isLoading,
    required this.onSelect,
  });

  final List<ProductionOrder> orders;
  final int? selectedOrderId;
  final bool isHistory;
  final bool isLoading;
  final ValueChanged<ProductionOrder> onSelect;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  isHistory ? 'History' : 'Queue',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              if (isLoading)
                const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
        Expanded(
          child: orders.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      isHistory
                          ? 'No completed orders yet.'
                          : 'No active orders.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.secondaryText),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                  itemCount: orders.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final order = orders[index];
                    final selected = order.id == selectedOrderId;
                    return _OrderQueueTile(
                      order: order,
                      isHistory: isHistory,
                      selected: selected,
                      onTap: () => onSelect(order),
                    );
                  },
                ),
        ),
      ],
    ),
  );
}

class _OrderQueueTile extends StatelessWidget {
  const _OrderQueueTile({
    required this.order,
    required this.isHistory,
    required this.selected,
    required this.onTap,
  });

  final ProductionOrder order;
  final bool isHistory;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.accent : AppColors.border;
    return Material(
      color: selected ? AppColors.elevated : AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Table ${order.tableNumber}',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (!isHistory && order.hasNewChanges)
                    const _StatusTag(label: 'UPDATED', color: AppColors.accent),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _formatDate(order.createdAt),
                style: const TextStyle(color: AppColors.secondaryText),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${order.items.length} items',
                      style: const TextStyle(color: AppColors.secondaryText),
                    ),
                  ),
                  Text(
                    '${order.readyCount}/${order.items.length} ready',
                    style: const TextStyle(color: AppColors.secondaryText),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderDetails extends StatelessWidget {
  const _OrderDetails({
    super.key,
    required this.order,
    required this.isHistory,
    required this.isMutating,
    required this.onReadyChanged,
  });

  final ProductionOrder order;
  final bool isHistory;
  final bool isMutating;
  final Future<void> Function(ProductionOrder, ProductionOrderItem, bool)
  onReadyChanged;

  @override
  Widget build(BuildContext context) {
    final activeItems = order.items.where((item) => !item.isReady).toList();
    final readyItems = order.items.where((item) => item.isReady).toList();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Table ${order.tableNumber}',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Received ${_formatDate(order.createdAt)}',
                      style: const TextStyle(color: AppColors.secondaryText),
                    ),
                  ],
                ),
              ),
              if (isHistory)
                const _StatusTag(label: 'COMPLETED', color: AppColors.paid),
            ],
          ),
          const SizedBox(height: 20),
          if (activeItems.isNotEmpty) ...[
            const _SectionHeading(title: 'ACTIVE'),
            const SizedBox(height: 8),
            for (final item in activeItems)
              _ProductionItemTile(
                item: item,
                isHistory: isHistory,
                isMutating: isMutating,
                onPressed: isHistory
                    ? null
                    : () => onReadyChanged(order, item, true),
              ),
            const SizedBox(height: 14),
          ],
          if (readyItems.isNotEmpty) ...[
            _SectionHeading(title: isHistory ? 'ORDER ITEMS' : 'READY'),
            const SizedBox(height: 8),
            for (final item in readyItems)
              _ProductionItemTile(
                item: item,
                isHistory: isHistory,
                isMutating: isMutating,
                onPressed: () => onReadyChanged(order, item, false),
              ),
          ],
        ],
      ),
    );
  }
}

class _ProductionItemTile extends StatelessWidget {
  const _ProductionItemTile({
    required this.item,
    required this.isHistory,
    required this.isMutating,
    required this.onPressed,
  });

  final ProductionOrderItem item;
  final bool isHistory;
  final bool isMutating;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ready = item.isReady;
    final itemLabel = item.pricingMode == 'per_50ml' && item.volumeMl != null
        ? '${item.name} — ${item.volumeMl} ml × ${item.quantity}'
        : '${item.name} × ${item.quantity}';
    final textStyle = TextStyle(
      fontWeight: FontWeight.w600,
      decoration: ready ? TextDecoration.lineThrough : null,
      color: ready ? AppColors.secondaryText : AppColors.text,
    );
    final metadata = <String>[
      if (item.courseNumber != null) 'Course ${item.courseNumber}',
      if (item.waitMinutes != null) '${item.waitMinutes} min',
    ];
    return Card(
      color: ready ? AppColors.surface : AppColors.elevated,
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    itemLabel,
                    style: textStyle,
                  ),
                ),
                if (!isHistory || ready)
                  FilledButton.tonalIcon(
                    onPressed: isMutating ? null : onPressed,
                    icon: Icon(ready ? Icons.undo : Icons.check),
                    label: Text(
                      ready ? (isHistory ? 'Reopen' : 'Undo') : 'Ready',
                    ),
                  )
                else if (ready)
                  const Icon(Icons.check_circle, color: AppColors.paid),
              ],
            ),
            if (item.variantName != null) ...[
              const SizedBox(height: 5),
              Text(
                item.variantName!,
                style: const TextStyle(color: AppColors.secondaryText),
              ),
            ],
            if (metadata.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                metadata.join(' · '),
                style: const TextStyle(color: AppColors.secondaryText),
              ),
            ],
            if (item.waiterComment != null &&
                item.waiterComment!.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                item.waiterComment!,
                style: const TextStyle(color: AppColors.accent),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EmptyDetails extends StatelessWidget {
  const _EmptyDetails({required this.isHistory});
  final bool isHistory;

  @override
  Widget build(BuildContext context) => Card(
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          isHistory
              ? 'Select a completed order to review.'
              : 'Select an order to view its items.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.secondaryText),
        ),
      ),
    ),
  );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => Text(
    title,
    style: const TextStyle(
      color: AppColors.secondaryText,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.1,
    ),
  );
}

class _StatusTag extends StatelessWidget {
  const _StatusTag({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.5)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

String _formatDate(DateTime value) {
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(local.day)}.${two(local.month)} ${two(local.hour)}:${two(local.minute)}';
}
