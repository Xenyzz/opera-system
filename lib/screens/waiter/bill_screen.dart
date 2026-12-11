import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/bill.dart';
import '../../models/bill_item.dart';
import '../../models/menu_item.dart';
import '../../models/menu_variant.dart';
import '../../providers/bill_provider.dart';
import '../../providers/menu_provider.dart';
import '../../providers/table_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common/app_card.dart';

class BillScreen extends StatefulWidget {
  const BillScreen({
    super.key,
    required this.billId,
    required this.tableNumber,
  });
  final int billId;
  final int tableNumber;

  @override
  State<BillScreen> createState() => _BillScreenState();
}

class _BillScreenState extends State<BillScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<BillProvider>().loadBill(widget.billId);
    });
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _addItem() async {
    final added = await showDialog<bool>(
      context: context,
      builder: (_) => _AddBillItemDialog(),
    );
    if (added == true) _message('Item added to the bill.');
  }

  Future<void> _editItem(BillItem item) async {
    final menu = context.read<MenuProvider>();
    if (item.menuItemId != null) await menu.load(force: true);
    if (!mounted) return;
    final menuMatches = menu.items.where(
      (candidate) => candidate.id == item.menuItemId,
    );
    final menuItem = menuMatches.isEmpty ? null : menuMatches.first;
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _EditBillItemDialog(item: item, menuItem: menuItem),
    );
    if (changed == true) _message('Bill item updated.');
  }

  Future<void> _deleteItem(BillItem item) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove item?'),
        content: Text('Remove "${item.itemName}" from this bill?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    final ok = await context.read<BillProvider>().deleteItem(item.id);
    if (ok) _message('Bill item removed.');
  }

  Future<void> _editDiscount(Bill bill) async {
    final controller = TextEditingController(
      text: bill.discountPercent.toStringAsFixed(2),
    );
    final value = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bill discount (%)'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: '0-100'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final normalized = controller.text.replaceAll(',', '.');
              final percent = double.tryParse(normalized);
              if (percent != null &&
                  percent >= 0 &&
                  percent <= 100 &&
                  (!normalized.contains('.') ||
                      normalized.split('.').last.length <= 2)) {
                Navigator.pop(context, percent);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !mounted) return;
    final ok = await context.read<BillProvider>().updateDiscount(value);
    if (ok) _message('Discount updated.');
  }

  Future<void> _send(Bill bill) async {
    final message = await context.read<BillProvider>().sendToProduction();
    if (!mounted) return;
    _message(
      message ??
          context.read<BillProvider>().errorMessage ??
          'Could not send order.',
    );
  }

  Future<void> _pay(Bill bill) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pay bill?'),
        content: Text(
          'Confirm that bill #${bill.id} was paid using the external terminal.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm payment'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    final provider = context.read<BillProvider>();
    final ok = await provider.payBill();
    if (!mounted) return;
    if (ok) {
      await context.read<TableProvider>().load();
      if (mounted) _message('Bill marked as paid.');
    } else {
      _message(provider.errorMessage ?? 'Payment failed.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('Table ${widget.tableNumber} | Bill #${widget.billId}'),
      actions: [
        IconButton(
          tooltip: 'Refresh bill',
          onPressed: () => context.read<BillProvider>().loadBill(widget.billId),
          icon: const Icon(Icons.refresh),
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: SafeArea(
      child: Consumer<BillProvider>(
        builder: (context, provider, _) {
          final bill = provider.bill?.id == widget.billId
              ? provider.bill
              : null;
          if (provider.isLoading && bill == null)
            return const LoadingView(label: 'Loading bill...');
          if (bill == null) {
            return ErrorView(
              message: provider.errorMessage ?? 'Bill could not be loaded.',
              onRetry: () => provider.loadBill(widget.billId),
            );
          }
          return _content(bill, provider);
        },
      ),
    ),
  );

  Widget _content(Bill bill, BillProvider provider) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 900;
      final details = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _statusLabel(bill.status),
                        style: TextStyle(
                          color: _statusColor(bill.status),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      _dateTime(bill.createdAt),
                      style: const TextStyle(color: AppColors.secondaryText),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _amountRow('Subtotal', bill.subtotal),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Expanded(child: Text('Discount')),
                    if (bill.isOpen)
                      TextButton(
                        onPressed: provider.isMutating
                            ? null
                            : () => _editDiscount(bill),
                        child: Text(
                          '${bill.discountPercent.toStringAsFixed(2)}%  Edit',
                        ),
                      )
                    else
                      Text('${bill.discountPercent.toStringAsFixed(2)}%'),
                    const SizedBox(width: 10),
                    Text('- ${bill.discountAmount.toStringAsFixed(2)}'),
                  ],
                ),
                const Divider(height: 24),
                _amountRow('Total', bill.total, strong: true),
              ],
            ),
          ),
          if (bill.isOpen) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed:
                  bill.items.isEmpty ||
                      provider.isSending ||
                      provider.isMutating
                  ? null
                  : () => _send(bill),
              icon: provider.isSending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.outgoing_mail),
              label: Text(
                bill.sentAt == null ? 'Send order' : 'Send changes again',
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed:
                  bill.items.isEmpty ||
                      provider.isMutating ||
                      provider.isSending
                  ? null
                  : () => _pay(bill),
              icon: const Icon(Icons.payments_outlined),
              label: const Text('Pay bill'),
            ),
          ],
        ],
      );

      final itemList = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Items (${bill.items.length})',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              if (bill.isOpen)
                FilledButton.tonalIcon(
                  onPressed: provider.isMutating ? null : _addItem,
                  icon: const Icon(Icons.add),
                  label: const Text('Add item'),
                ),
            ],
          ),
          if (bill.sentAt != null) ...[
            const SizedBox(height: 4),
            Text(
              'Last sent: ${_dateTime(bill.sentAt!)}',
              style: const TextStyle(color: AppColors.secondaryText),
            ),
          ],
          const SizedBox(height: 10),
          Expanded(
            child: bill.items.isEmpty
                ? const EmptyView(
                    title: 'No items',
                    subtitle: 'Add items before sending or paying this bill.',
                  )
                : ListView.separated(
                    itemCount: bill.items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) => _BillItemTile(
                      item: bill.items[index],
                      editable: bill.isOpen && !provider.isMutating,
                      onEdit: () => _editItem(bill.items[index]),
                      onDelete: () => _deleteItem(bill.items[index]),
                    ),
                  ),
          ),
          if (provider.errorMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                provider.errorMessage!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      );

      return Padding(
        padding: const EdgeInsets.all(16),
        child: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 7, child: itemList),
                  const SizedBox(width: 16),
                  SizedBox(
                    width: 320,
                    child: SingleChildScrollView(child: details),
                  ),
                ],
              )
            : Column(
                children: [
                  Expanded(child: itemList),
                  const SizedBox(height: 12),
                  details,
                ],
              ),
      );
    },
  );
}

class _BillItemTile extends StatelessWidget {
  const _BillItemTile({
    required this.item,
    required this.editable,
    required this.onEdit,
    required this.onDelete,
  });
  final BillItem item;
  final bool editable;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.itemName,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (item.variantName != null)
                  Text(
                    item.variantName!,
                    style: const TextStyle(color: AppColors.secondaryText),
                  ),
                const SizedBox(height: 5),
                Text(
                  item.pricingMode == 'per_50ml'
                      ? '${item.pricePer50Ml!.toStringAsFixed(2)} / 50 ml · ${item.volumeMl} ml × ${item.quantity} = ${item.lineTotal.toStringAsFixed(2)}'
                      : '${item.unitPrice.toStringAsFixed(2)} × ${item.quantity} = ${item.lineTotal.toStringAsFixed(2)}',
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(
                      item.courseNumber == null
                          ? 'Card —'
                          : 'Card ${item.courseNumber}',
                      style: const TextStyle(color: AppColors.secondaryText),
                    ),
                    Text(
                      item.targetStation == 'bar' ? 'Bar' : 'Kitchen',
                      style: const TextStyle(color: AppColors.secondaryText),
                    ),
                    if (item.waitMinutes != null)
                      Text(
                        'Wait ${item.waitMinutes} min',
                        style: const TextStyle(color: AppColors.secondaryText),
                      ),
                    if (item.waiterComment?.isNotEmpty == true)
                      Text(
                        'Note: ${item.waiterComment}',
                        style: const TextStyle(color: AppColors.secondaryText),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (editable)
            PopupMenuButton<String>(
              onSelected: (value) => value == 'edit' ? onEdit() : onDelete(),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Remove')),
              ],
            ),
        ],
      ),
    ),
  );
}

Widget _amountRow(String label, double value, {bool strong = false}) => Row(
  children: [
    Expanded(
      child: Text(
        label,
        style: strong ? const TextStyle(fontWeight: FontWeight.w700) : null,
      ),
    ),
    Text(
      value.toStringAsFixed(2),
      style: strong
          ? const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)
          : null,
    ),
  ],
);

String _dateTime(DateTime value) {
  final date = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(date.day)}.${two(date.month)}.${date.year} ${two(date.hour)}:${two(date.minute)}';
}

String _statusLabel(String status) => switch (status) {
  'open' => 'Open',
  'paid' => 'Paid',
  _ => status,
};

Color _statusColor(String status) => switch (status) {
  'open' => AppColors.occupied,
  'paid' => AppColors.paid,
  _ => AppColors.secondaryText,
};

class _AddBillItemDialog extends StatefulWidget {
  @override
  State<_AddBillItemDialog> createState() => _AddBillItemDialogState();
}

class _AddBillItemDialogState extends State<_AddBillItemDialog> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController(text: '1');
  final _volume = TextEditingController();
  final _course = TextEditingController();
  final _comment = TextEditingController();
  final _customName = TextEditingController();
  final _customPrice = TextEditingController();
  String _mode = 'menu';
  String _station = 'kitchen';
  MenuItem? _selected;
  MenuVariant? _variant;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<MenuProvider>().load(force: true);
    });
  }

  @override
  void dispose() {
    _quantity.dispose();
    _volume.dispose();
    _course.dispose();
    _comment.dispose();
    _customName.dispose();
    _customPrice.dispose();
    super.dispose();
  }

  int? get _courseNumber => int.tryParse(_course.text.trim());

  Future<void> _submit() async {
    if (_submitting || !_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    final provider = context.read<BillProvider>();
    final quantity = int.parse(_quantity.text);
    final course = _courseNumber;
    final comment = _comment.text.trim().isEmpty ? null : _comment.text.trim();
    final success = _mode == 'menu'
        ? _selected != null &&
              await provider.addMenuItem(
                item: _selected!,
                variant: _variant,
                quantity: quantity,
                volumeMl: _selected!.pricingMode == 'per_50ml'
                    ? int.parse(_volume.text)
                    : null,
                courseNumber: course,
                comment: comment,
              )
        : await provider.addCustomItem(
            name: _customName.text.trim(),
            price: double.parse(_customPrice.text.replaceAll(',', '.')),
            quantity: quantity,
            station: _station,
            courseNumber: course,
            comment: comment,
          );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (success) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add bill item'),
    content: SizedBox(
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'menu',
                    label: Text('Menu item'),
                    icon: Icon(Icons.restaurant_menu),
                  ),
                  ButtonSegment(
                    value: 'custom',
                    label: Text('Custom'),
                    icon: Icon(Icons.edit),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: _submitting
                    ? null
                    : (selection) => setState(() => _mode = selection.first),
              ),
              const SizedBox(height: 16),
              if (_mode == 'menu') _menuFields() else _customFields(),
              const SizedBox(height: 12),
              TextFormField(
                controller: _quantity,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Quantity'),
                validator: (value) =>
                    int.tryParse(value ?? '') == null || int.parse(value!) < 1
                    ? 'Enter a quantity above 0'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _course,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Card number (optional)',
                ),
                validator: (value) =>
                    value == null ||
                        value.isEmpty ||
                        (int.tryParse(value) ?? 0) > 0
                    ? null
                    : 'Enter a positive number',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _comment,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Comment (optional)',
                ),
              ),
              Consumer<BillProvider>(
                builder: (context, provider, _) => provider.errorMessage == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          provider.errorMessage!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _submitting ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _submitting ? null : _submit,
        child: _submitting
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Add'),
      ),
    ],
  );

  Widget _menuFields() => Consumer<MenuProvider>(
    builder: (context, menu, _) {
      if (menu.isLoading && menu.items.isEmpty)
        return const Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(),
        );
      if (menu.errorMessage != null && menu.items.isEmpty) {
        return Column(
          children: [
            Text(menu.errorMessage!),
            TextButton(
              onPressed: () => menu.load(force: true),
              child: const Text('Retry menu'),
            ),
          ],
        );
      }
      if (menu.items.isEmpty) return const Text('No active menu items.');
      _selected ??= menu.items.first;
      return Column(
        children: [
          DropdownButtonFormField<MenuItem>(
            value: _selected,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Menu item'),
            items: menu.items
                .map(
                  (item) => DropdownMenuItem(
                    value: item,
                    child: Text(
                      '${item.name} | ${item.price.toStringAsFixed(2)}${item.pricingMode == 'per_50ml' ? ' / 50 ml' : ''}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (item) => setState(() {
              _selected = item;
              _variant = null;
              _volume.clear();
            }),
          ),
          if (_selected != null && _selected!.variants.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<MenuVariant?>(
              value: _variant,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Variant (optional)',
              ),
              items: [
                const DropdownMenuItem<MenuVariant?>(
                  value: null,
                  child: Text('No variant'),
                ),
                ..._selected!.variants.map(
                  (variant) => DropdownMenuItem<MenuVariant?>(
                    value: variant,
                    child: Text(
                      variant.priceOverride == null
                          ? variant.name
                          : '${variant.name} | ${variant.priceOverride!.toStringAsFixed(2)}',
                    ),
                  ),
                ),
              ],
              onChanged: (variant) => setState(() => _variant = variant),
            ),
          ],
          if (_selected?.pricingMode == 'per_50ml') ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _volume,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Serving volume (ml)',
              ),
              validator: (value) {
                final volume = int.tryParse((value ?? '').trim());
                return volume == null || volume <= 0
                    ? 'Enter a volume above 0 ml'
                    : null;
              },
            ),
          ],
          if (_selected?.waitMinutes != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Standard wait: ${_selected!.waitMinutes} min',
                  style: const TextStyle(color: AppColors.secondaryText),
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget _customFields() => Column(
    children: [
      TextFormField(
        controller: _customName,
        maxLength: 150,
        decoration: const InputDecoration(labelText: 'Item name'),
        validator: (value) =>
            value == null || value.trim().isEmpty ? 'Enter an item name' : null,
      ),
      const SizedBox(height: 8),
      TextFormField(
        controller: _customPrice,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(labelText: 'Unit price'),
        validator: (value) {
          final normalized = (value ?? '').replaceAll(',', '.');
          final price = double.tryParse(normalized);
          return price == null ||
                  price < 0 ||
                  (normalized.contains('.') &&
                      normalized.split('.').last.length > 2)
              ? 'Enter a valid price with up to 2 decimals'
              : null;
        },
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        value: _station,
        decoration: const InputDecoration(labelText: 'Preparation station'),
        items: const [
          DropdownMenuItem(value: 'kitchen', child: Text('Kitchen')),
          DropdownMenuItem(value: 'bar', child: Text('Bar')),
        ],
        onChanged: (value) => setState(() => _station = value ?? 'kitchen'),
      ),
    ],
  );
}

class _EditBillItemDialog extends StatefulWidget {
  const _EditBillItemDialog({required this.item, this.menuItem});
  final BillItem item;
  final MenuItem? menuItem;

  @override
  State<_EditBillItemDialog> createState() => _EditBillItemDialogState();
}

class _EditBillItemDialogState extends State<_EditBillItemDialog> {
  late final TextEditingController _quantity = TextEditingController(
    text: '${widget.item.quantity}',
  );
  late final TextEditingController _volume = TextEditingController(
    text: widget.item.volumeMl?.toString() ?? '',
  );
  late final TextEditingController _course = TextEditingController(
    text: widget.item.courseNumber?.toString() ?? '',
  );
  late final TextEditingController _comment = TextEditingController(
    text: widget.item.waiterComment ?? '',
  );
  late MenuVariant? _variant = _findCurrentVariant(
    widget.menuItem,
    widget.item,
  );
  bool _saving = false;

  @override
  void dispose() {
    _quantity.dispose();
    _volume.dispose();
    _course.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final quantity = int.tryParse(_quantity.text);
    final course = _course.text.trim().isEmpty
        ? null
        : int.tryParse(_course.text);
    if (quantity == null ||
        quantity < 1 ||
        (_course.text.trim().isNotEmpty && (course == null || course < 1)))
      return;
    final volume = widget.item.pricingMode == 'per_50ml'
        ? int.tryParse(_volume.text.trim())
        : null;
    if (widget.item.pricingMode == 'per_50ml' &&
        (volume == null || volume <= 0))
      return;
    final changes = <String, dynamic>{
      'quantity': quantity,
      'course_number': course,
      'waiter_comment': _comment.text.trim().isEmpty
          ? null
          : _comment.text.trim(),
    };
    if (volume != null) changes['volume_ml'] = volume;
    if (widget.item.menuItemId != null &&
        _variant?.id != widget.item.variantId) {
      changes['variant_id'] = _variant?.id;
    }
    setState(() => _saving = true);
    final updated = await context.read<BillProvider>().updateItem(
      widget.item.id,
      changes,
    );
    if (!mounted) return;
    if (updated)
      Navigator.pop(context, true);
    else
      setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Edit ${widget.item.itemName}'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _quantity,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Quantity'),
          ),
          if (widget.item.pricingMode == 'per_50ml') ...[
            const SizedBox(height: 12),
            TextField(
              controller: _volume,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Serving volume (ml)',
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _course,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Card number'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _comment,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Comment'),
          ),
          Consumer<BillProvider>(
            builder: (context, provider, _) => provider.errorMessage == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      provider.errorMessage!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
          ),
          if (widget.menuItem != null &&
              widget.menuItem!.variants.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<MenuVariant?>(
              value: _variant,
              decoration: const InputDecoration(labelText: 'Variant'),
              items: [
                const DropdownMenuItem<MenuVariant?>(
                  value: null,
                  child: Text('No variant'),
                ),
                if (_variant != null &&
                    !widget.menuItem!.variants.any(
                      (variant) => variant.id == _variant!.id,
                    ))
                  DropdownMenuItem<MenuVariant?>(
                    value: _variant,
                    child: Text(_variant!.name),
                  ),
                ...widget.menuItem!.variants.map(
                  (variant) => DropdownMenuItem<MenuVariant?>(
                    value: variant,
                    child: Text(variant.name),
                  ),
                ),
              ],
              onChanged: (value) => setState(() => _variant = value),
            ),
          ],
          if (widget.item.waitMinutes != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'Wait time: ${widget.item.waitMinutes} min (set by menu)',
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: _saving
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Save'),
      ),
    ],
  );
}

MenuVariant? _findCurrentVariant(MenuItem? menuItem, BillItem item) {
  if (menuItem != null) {
    for (final variant in menuItem.variants) {
      if (variant.id == item.variantId) return variant;
    }
  }
  if (item.variantId == null || item.menuItemId == null) return null;
  return MenuVariant(
    id: item.variantId!,
    menuItemId: item.menuItemId!,
    name: item.variantName ?? 'Current variant',
    priceOverride: null,
    isActive: false,
  );
}
