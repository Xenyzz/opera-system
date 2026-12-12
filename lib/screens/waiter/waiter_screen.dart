import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/restaurant_table.dart';
import '../../models/table_status.dart';
import '../../models/user.dart';
import '../../providers/auth_provider.dart';
import '../../providers/table_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common/app_card.dart';
import 'bill_history_screen.dart';
import 'table_detail_screen.dart';

class WaiterScreen extends StatefulWidget {
  const WaiterScreen({super.key, required this.user});
  final User user;

  @override
  State<WaiterScreen> createState() => _WaiterScreenState();
}

class _WaiterScreenState extends State<WaiterScreen> {
  TableProvider? _provider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _provider = context.read<TableProvider>();
        _provider!.startAutoRefresh();
      }
    });
  }

  @override
  void dispose() {
    _provider?.stopAutoRefresh();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          toolbarHeight: 68,
          title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Opera', style: TextStyle(fontWeight: FontWeight.w700)),
            Text('\u0421\u0438\u0441\u0442\u0435\u043c\u0430 \u0443\u043f\u0440\u0430\u0432\u043b\u0435\u043d\u0438\u044f \u0440\u0435\u0441\u0442\u043e\u0440\u0430\u043d\u043e\u043c', style: TextStyle(fontSize: 12, color: AppColors.secondaryText)),
          ]),
          actions: [
            IconButton(
              tooltip: 'История чеков',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const BillHistoryScreen(),
                ),
              ),
              icon: const Icon(Icons.history),
            ),
            if (MediaQuery.sizeOf(context).width > 620)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(widget.user.username),
                  Text(widget.user.roleName, style: const TextStyle(fontSize: 12, color: AppColors.secondaryText)),
                ]),
              ),
            IconButton(
              tooltip: '\u0412\u044b\u0439\u0442\u0438',
              onPressed: () => context.read<AuthProvider>().logout(),
              icon: const Icon(Icons.logout),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Consumer<TableProvider>(
              builder: (context, tables, _) => Column(children: [
                Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('\u0421\u0442\u043e\u043b\u044b', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text('\u0417\u0430\u043d\u044f\u0442\u043e: ${tables.occupiedCount}', style: const TextStyle(color: AppColors.secondaryText)),
                  ])),
                  IconButton.filledTonal(
                    tooltip: '\u041e\u0431\u043d\u043e\u0432\u0438\u0442\u044c \u0441\u0442\u043e\u043b\u044b',
                    onPressed: tables.isLoading ? null : () => tables.load(),
                    icon: const Icon(Icons.refresh),
                  ),
                ]),
                const SizedBox(height: 12),
                Expanded(
                  child: LayoutBuilder(builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 900;
                    final columns = constraints.maxWidth < 560 ? 2 : constraints.maxWidth < 900 ? 3 : 5;
                    final grid = _tableContent(tables, columns);
                    if (!wide) {
                      return Column(children: [
                        Expanded(child: grid),
                        const SizedBox(height: 12),
                        const _Legend(compact: true),
                      ]);
                    }
                    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(flex: 5, child: grid),
                      const SizedBox(width: 16),
                      const SizedBox(width: 220, child: _Legend()),
                    ]);
                  }),
                ),
              ]),
            ),
          ),
        ),
      );

  Widget _tableContent(TableProvider provider, int columns) {
    if (provider.isLoading && !provider.hasLoaded) return const LoadingView(label: '\u0417\u0430\u0433\u0440\u0443\u0437\u043a\u0430 \u0441\u0442\u043e\u043b\u043e\u0432...');
    if (provider.errorMessage != null && !provider.hasLoaded) {
      return ErrorView(message: provider.errorMessage!, onRetry: () => provider.load());
    }
    if (provider.tables.isEmpty && provider.hasLoaded) {
      return const EmptyView(title: '\u0421\u0442\u043e\u043b\u044b \u043d\u0435 \u043d\u0430\u0439\u0434\u0435\u043d\u044b', subtitle: '\u0421\u043f\u0438\u0441\u043e\u043a \u0441\u0442\u043e\u043b\u043e\u0432 \u043f\u0443\u0441\u0442.');
    }
    return RefreshIndicator(
      onRefresh: () => provider.load(),
      color: AppColors.accent,
      child: GridView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: columns == 2 ? 1.65 : 1.35,
        ),
        itemCount: provider.tables.length,
        itemBuilder: (context, index) => _TableTile(
          table: provider.tables[index],
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => TableDetailScreen(table: provider.tables[index]),
          )),
        ),
      ),
    );
  }
}

class _TableTile extends StatelessWidget {
  const _TableTile({required this.table, required this.onTap});
  final RestaurantTable table;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = switch (table.status) {
      TableStatus.free => AppColors.free,
      TableStatus.occupied => AppColors.occupied,
      TableStatus.paid => AppColors.paid,
    };
    return Semantics(
      button: true,
      label: 'Table ${table.tableNumber}, ${table.status.label}',
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border(left: BorderSide(color: color, width: 4)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('${table.tableNumber}', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
              Row(children: [
                Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Flexible(child: Text(table.status.label, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: color, fontWeight: FontWeight.w600))),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final items = [
      (AppColors.free, '\u0421\u0432\u043e\u0431\u043e\u0434\u0435\u043d'),
      (AppColors.occupied, '\u0417\u0430\u043d\u044f\u0442'),
      (AppColors.paid, '\u041e\u043f\u043b\u0430\u0447\u0435\u043d'),
    ];
    final children = items.map((item) => Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 10, height: 10, decoration: BoxDecoration(color: item.$1, shape: BoxShape.circle)),
      const SizedBox(width: 7),
      Text(item.$2, style: const TextStyle(color: AppColors.secondaryText)),
    ])).toList();
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: compact
          ? Wrap(spacing: 18, runSpacing: 8, alignment: WrapAlignment.center, children: children)
          : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              const Text('\u0421\u0442\u0430\u0442\u0443\u0441\u044b', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 16),
              ...children.map((child) => Padding(padding: const EdgeInsets.only(bottom: 12), child: child)),
            ]),
    );
  }
}
