import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/menu_category.dart';
import '../../models/menu_item.dart';
import '../../models/menu_variant.dart';
import '../../providers/bill_provider.dart';
import '../../providers/menu_provider.dart';
import '../../theme/app_colors.dart';

enum _CatalogFilter { all, food, drinks, popular, recent }
enum _CatalogSort { menu, alphabetical }

class _CatalogGroup {
  const _CatalogGroup(this.title, this.items);

  final String title;
  final List<MenuItem> items;
}

class _ItemChoice {
  const _ItemChoice({this.variant, this.volumeMl});

  final MenuVariant? variant;
  final int? volumeMl;
}

class AddBillItemScreen extends StatefulWidget {
  const AddBillItemScreen({super.key});

  @override
  State<AddBillItemScreen> createState() => _AddBillItemScreenState();
}

class _AddBillItemScreenState extends State<AddBillItemScreen> {
  static final Map<int, int> _sessionUsage = {};
  static final List<int> _recentItemIds = [];

  final _search = TextEditingController();
  String _query = '';
  _CatalogFilter _filter = _CatalogFilter.all;
  _CatalogSort _sort = _CatalogSort.menu;
  final Set<String> _stations = {};
  int? _selectedCategoryId;
  int _addedCount = 0;
  int? _addingItemId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<MenuProvider>().load();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppBar(
      title: const Text('Добавить позицию'),
      leading: IconButton(
        tooltip: 'Закрыть',
        onPressed: () => Navigator.pop(context),
        icon: const Icon(Icons.close),
      ),
    ),
    body: SafeArea(
      top: false,
      child: Consumer<MenuProvider>(
        builder: (context, menu, _) {
          if (menu.isLoading && menu.items.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (menu.errorMessage != null && menu.items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(menu.errorMessage!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => menu.load(force: true),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Повторить загрузку'),
                    ),
                  ],
                ),
              ),
            );
          }
          return _catalogLayout(menu);
        },
      ),
    ),
  );

  Widget _catalogLayout(MenuProvider menu) => LayoutBuilder(
    builder: (context, constraints) {
      final tablet = constraints.maxWidth >= 760;
      return Column(
        children: [
          _searchField(),
          _quickFilters(),
          _stationFilters(),
          if (!tablet) _mobileCategoryFilters(menu.categories),
          Expanded(
            child: tablet
                ? Row(
                    children: [
                      SizedBox(
                        width: 210,
                        child: _categoryRail(menu.categories),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(child: _catalogResults(menu)),
                    ],
                  )
                : _catalogResults(menu),
          ),
          if (_recentItemIds.isNotEmpty && _filter != _CatalogFilter.recent)
            _recentStrip(menu.items),
          _bottomBar(),
        ],
      );
    },
  );

  Widget _searchField() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
    child: TextField(
      controller: _search,
      onChanged: (value) => setState(() => _query = value),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Поиск по названию или категории…',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                tooltip: 'Очистить поиск',
                onPressed: () {
                  _search.clear();
                  setState(() => _query = '');
                },
                icon: const Icon(Icons.close),
              ),
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: AppColors.border),
        ),
      ),
    ),
  );

  Widget _quickFilters() {
    const entries = [
      (_CatalogFilter.all, 'Все', Icons.apps),
      (_CatalogFilter.food, 'Еда', Icons.restaurant),
      (_CatalogFilter.drinks, 'Напитки', Icons.local_cafe),
      (_CatalogFilter.popular, 'Популярное', Icons.star_outline),
      (_CatalogFilter.recent, 'Недавно использовали', Icons.history),
    ];
    return SizedBox(
      height: 48,
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        scrollDirection: Axis.horizontal,
        children: [
          for (final (filter, label, icon) in entries)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                avatar: Icon(icon, size: 18),
                label: Text(label),
                selected: _filter == filter,
                onSelected: (_) => setState(() => _filter = filter),
              ),
            ),
        ],
      ),
    );
  }

  Widget _stationFilters() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
    child: Wrap(
      spacing: 8,
      runSpacing: 0,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Станция:', style: Theme.of(context).textTheme.labelMedium),
        FilterChip(
          label: const Text('Бар'),
          selected: _stations.contains('bar'),
          onSelected: (selected) => _toggleStation('bar', selected),
        ),
        FilterChip(
          label: const Text('Кухня'),
          selected: _stations.contains('kitchen'),
          onSelected: (selected) => _toggleStation('kitchen', selected),
        ),
        if (_stations.isNotEmpty)
          TextButton(
            onPressed: () => setState(_stations.clear),
            child: const Text('Сбросить'),
          ),
        ChoiceChip(
          label: const Text('По меню'),
          selected: _sort == _CatalogSort.menu,
          onSelected: (_) => setState(() => _sort = _CatalogSort.menu),
        ),
        ChoiceChip(
          label: const Text('А–Я'),
          selected: _sort == _CatalogSort.alphabetical,
          onSelected: (_) => setState(() => _sort = _CatalogSort.alphabetical),
        ),
      ],
    ),
  );

  void _toggleStation(String station, bool selected) {
    setState(() {
      if (selected) {
        _stations.add(station);
      } else {
        _stations.remove(station);
      }
    });
  }

  MenuCategory? _categoryById(List<MenuCategory> categories, int? id) {
    if (id == null) return null;
    for (final category in categories) {
      if (category.id == id) return category;
    }
    return null;
  }

  List<MenuCategory> _orderedCategories(List<MenuCategory> categories) {
    final children = <int, List<MenuCategory>>{};
    for (final category in categories) {
      final parentId = category.parentId;
      if (parentId != null) {
        children.putIfAbsent(parentId, () => []).add(category);
      }
    }
    for (final entries in children.values) {
      entries.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    }
    final roots =
        categories.where((category) => category.parentId == null).toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final result = <MenuCategory>[];
    void visit(MenuCategory category) {
      result.add(category);
      for (final child in children[category.id] ?? const <MenuCategory>[]) {
        visit(child);
      }
    }

    for (final root in roots) {
      visit(root);
    }
    return result;
  }

  List<MenuCategory> _childrenOf(List<MenuCategory> categories, int parentId) =>
      categories.where((category) => category.parentId == parentId).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  int? _selectedRootId(List<MenuCategory> categories) {
    var category = _categoryById(categories, _selectedCategoryId);
    while (category?.parentId != null) {
      category = _categoryById(categories, category!.parentId);
    }
    return category?.id;
  }

  Widget _mobileCategoryFilters(List<MenuCategory> categories) {
    final roots =
        categories.where((category) => category.parentId == null).toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final selectedRoot = _selectedRootId(categories);
    final children = selectedRoot == null
        ? const <MenuCategory>[]
        : _childrenOf(categories, selectedRoot);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 42,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              _categoryChip('Все категории', null),
              for (final root in roots) _categoryChip(root.name, root.id),
            ],
          ),
        ),
        if (children.isNotEmpty)
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(left: 24, right: 12),
              children: [
                for (final child in children)
                  _categoryChip(child.name, child.id, compact: true),
              ],
            ),
          ),
      ],
    );
  }

  Widget _categoryChip(String label, int? id, {bool compact = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: ChoiceChip(
          label: Text(label),
          visualDensity: compact
              ? VisualDensity.compact
              : VisualDensity.standard,
          selected: _selectedCategoryId == id,
          onSelected: (_) => setState(() => _selectedCategoryId = id),
        ),
      );

  Widget _categoryRail(List<MenuCategory> categories) {
    final roots =
        categories.where((category) => category.parentId == null).toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final selectedRoot = _selectedRootId(categories);
    final children = selectedRoot == null
        ? const <MenuCategory>[]
        : _childrenOf(categories, selectedRoot);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text('Категории', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        _railTile('Все категории', null, Icons.grid_view),
        for (final root in roots)
          _railTile(root.name, root.id, Icons.folder_outlined),
        if (children.isNotEmpty) ...[
          const Divider(height: 20),
          for (final child in children)
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: _railTile(
                child.name,
                child.id,
                Icons.subdirectory_arrow_right,
              ),
            ),
        ],
      ],
    );
  }

  Widget _railTile(String label, int? id, IconData icon) => ListTile(
    dense: true,
    selected: _selectedCategoryId == id,
    leading: Icon(icon, size: 19),
    title: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
    onTap: () => setState(() => _selectedCategoryId = id),
  );

  bool _isWithinCategory(MenuItem item, List<MenuCategory> categories) {
    if (_selectedCategoryId == null) return true;
    var category = _categoryById(categories, item.categoryId);
    while (category != null) {
      if (category.id == _selectedCategoryId) return true;
      category = _categoryById(categories, category.parentId);
    }
    return false;
  }

  String _categoryPath(MenuCategory category, List<MenuCategory> categories) {
    final path = <String>[category.name];
    var current = category;
    while (current.parentId != null) {
      final parent = _categoryById(categories, current.parentId);
      if (parent == null) break;
      path.insert(0, parent.name);
      current = parent;
    }
    return path.join(' / ');
  }

  List<MenuItem> _visibleItems(MenuProvider menu) {
    final query = _normalize(_query);
    var items = menu.items.where((item) {
      if (!_isWithinCategory(item, menu.categories)) return false;
      if (_stations.isNotEmpty && !_stations.contains(item.itemType)) {
        return false;
      }
      if (_filter == _CatalogFilter.food && item.itemType != 'kitchen') {
        return false;
      }
      if (_filter == _CatalogFilter.drinks && item.itemType != 'bar') {
        return false;
      }
      if (_filter == _CatalogFilter.popular &&
          !_sessionUsage.containsKey(item.id)) {
        return false;
      }
      if (_filter == _CatalogFilter.recent &&
          !_recentItemIds.contains(item.id)) {
        return false;
      }
      if (query.isEmpty) return true;
      final category = _categoryById(menu.categories, item.categoryId);
      final categoryText = category == null
          ? ''
          : _categoryPath(category, menu.categories);
      final stationText = item.itemType == 'bar'
          ? 'напитки бар drinks'
          : 'еда кухня food';
      return _normalize(
        '${item.name} ${item.description ?? ''} $categoryText $stationText',
      ).contains(query);
    }).toList();

    if (_filter == _CatalogFilter.recent) {
      items.sort(
        (a, b) => _recentItemIds
            .indexOf(a.id)
            .compareTo(_recentItemIds.indexOf(b.id)),
      );
    } else if (_filter == _CatalogFilter.popular) {
      items.sort(
        (a, b) =>
            (_sessionUsage[b.id] ?? 0).compareTo(_sessionUsage[a.id] ?? 0),
      );
    } else if (_sort == _CatalogSort.alphabetical) {
      items.sort((a, b) => _normalize(a.name).compareTo(_normalize(b.name)));
    }
    return items;
  }

  List<_CatalogGroup> _groups(MenuProvider menu, List<MenuItem> items) {
    if (items.isEmpty) return const [];
    if (_filter == _CatalogFilter.recent) {
      return [_CatalogGroup('Недавно использовали', items)];
    }
    final groups = <_CatalogGroup>[];
    for (final category in _orderedCategories(menu.categories)) {
      final inCategory = items
          .where((item) => item.categoryId == category.id)
          .toList();
      if (inCategory.isNotEmpty) {
        groups.add(
          _CatalogGroup(_categoryPath(category, menu.categories), inCategory),
        );
      }
    }
    final uncategorized = items
        .where((item) => item.categoryId == null)
        .toList();
    if (uncategorized.isNotEmpty) {
      groups.add(_CatalogGroup('Без категории', uncategorized));
    }
    return groups;
  }

  Widget _catalogResults(MenuProvider menu) {
    final items = _visibleItems(menu);
    final groups = _groups(menu, items);
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Text(
            _filter == _CatalogFilter.recent
                ? 'Здесь появятся позиции после добавления в чек.'
                : 'Ничего не найдено. Измените поиск или фильтры.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.secondaryText),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      itemCount: groups.length,
      itemBuilder: (context, index) {
        final group = groups[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        group.title,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      '${group.items.length}',
                      style: const TextStyle(color: AppColors.secondaryText),
                    ),
                  ],
                ),
              ),
              for (final item in group.items)
                _CatalogItemTile(
                  item: item,
                  stationLabel: item.itemType == 'bar' ? 'Бар' : 'Кухня',
                  busy: _addingItemId == item.id,
                  onAdd: () => _addFromCatalog(item, menu),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _recentStrip(List<MenuItem> allItems) {
    final byId = {for (final item in allItems) item.id: item};
    final recent = _recentItemIds
        .take(6)
        .map((id) => byId[id])
        .whereType<MenuItem>()
        .toList();
    if (recent.isEmpty) return const SizedBox.shrink();
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: AppColors.surface,
      child: Row(
        children: [
          const Icon(Icons.history, color: AppColors.accent, size: 19),
          const SizedBox(width: 8),
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final item in recent)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(
                      label: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () =>
                          _addFromCatalog(item, context.read<MenuProvider>()),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bottomBar() => Container(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
    decoration: const BoxDecoration(
      color: AppColors.surface,
      border: Border(top: BorderSide(color: AppColors.border)),
    ),
    child: SafeArea(
      top: false,
      child: Row(
        children: [
          OutlinedButton.icon(
            onPressed: _addingItemId == null ? _addCustomItem : null,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Своя позиция'),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              children: [
                const Icon(Icons.shopping_cart_outlined, size: 20),
                const SizedBox(width: 6),
                Text('$_addedCount'),
              ],
            ),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, _addedCount > 0),
            icon: const Icon(Icons.check),
            label: const Text('Готово'),
          ),
        ],
      ),
    ),
  );

  bool _requiresSize(MenuItem item, List<MenuCategory> categories) {
    final category = _categoryById(categories, item.categoryId);
    return category?.slug == 'alc-beer' || category?.slug == 'alc-cider';
  }

  Future<void> _addFromCatalog(MenuItem item, MenuProvider menu) async {
    if (_addingItemId != null) return;
    final mandatoryVariant = _requiresSize(item, menu.categories);
    final needsOptions =
        item.pricingMode == 'per_50ml' ||
        item.variants.isNotEmpty ||
        mandatoryVariant;
    var choice = const _ItemChoice();
    if (needsOptions) {
      final selected = await showModalBottomSheet<_ItemChoice>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: AppColors.surface,
        builder: (_) =>
            _ItemOptionsSheet(item: item, mandatoryVariant: mandatoryVariant),
      );
      if (selected == null || !mounted) return;
      choice = selected;
    }
    setState(() => _addingItemId = item.id);
    final success = await context.read<BillProvider>().addMenuItem(
      item: item,
      variant: choice.variant,
      quantity: 1,
      volumeMl: choice.volumeMl,
    );
    if (!mounted) return;
    setState(() {
      _addingItemId = null;
      if (success) {
        _addedCount++;
        _sessionUsage.update(item.id, (count) => count + 1, ifAbsent: () => 1);
        _recentItemIds.remove(item.id);
        _recentItemIds.insert(0, item.id);
        if (_recentItemIds.length > 20) _recentItemIds.removeLast();
      }
    });
    if (!success) {
      _showMessage(
        context.read<BillProvider>().errorMessage ??
            'Не удалось добавить позицию.',
        isError: true,
      );
    }
  }

  Future<void> _addCustomItem() async {
    final added = await showDialog<bool>(
      context: context,
      builder: (_) => const _CustomBillItemDialog(),
    );
    if (added != true || !mounted) return;
    setState(() => _addedCount++);
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
        ),
      );
  }

  String _normalize(String value) {
    final lowered = value.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
    const marks = {
      'ā': 'a',
      'č': 'c',
      'ē': 'e',
      'ģ': 'g',
      'ī': 'i',
      'ķ': 'k',
      'ļ': 'l',
      'ņ': 'n',
      'š': 's',
      'ū': 'u',
      'ž': 'z',
    };
    return lowered.replaceAllMapped(
      RegExp('[${marks.keys.join()}]'),
      (match) => marks[match[0]]!,
    );
  }
}

class _CatalogItemTile extends StatelessWidget {
  const _CatalogItemTile({
    required this.item,
    required this.stationLabel,
    required this.busy,
    required this.onAdd,
  });

  final MenuItem item;
  final String stationLabel;
  final bool busy;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Card(
    color: AppColors.surface,
    margin: const EdgeInsets.symmetric(vertical: 3),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                Text(
                  stationLabel,
                  style: const TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${item.price.toStringAsFixed(2)} €${item.pricingMode == 'per_50ml' ? ' / 50 мл' : ''}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            tooltip: 'Добавить ${item.name}',
            onPressed: busy ? null : onAdd,
            style: IconButton.styleFrom(backgroundColor: AppColors.accent),
            icon: busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.add, color: AppColors.background),
          ),
        ],
      ),
    ),
  );
}

class _ItemOptionsSheet extends StatefulWidget {
  const _ItemOptionsSheet({required this.item, required this.mandatoryVariant});

  final MenuItem item;
  final bool mandatoryVariant;

  @override
  State<_ItemOptionsSheet> createState() => _ItemOptionsSheetState();
}

class _ItemOptionsSheetState extends State<_ItemOptionsSheet> {
  final _formKey = GlobalKey<FormState>();
  final _volume = TextEditingController();
  MenuVariant? _variant;
  bool _variantError = false;

  @override
  void dispose() {
    _volume.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    if (widget.mandatoryVariant && _variant == null) {
      setState(() => _variantError = true);
      return;
    }
    Navigator.pop(
      context,
      _ItemChoice(
        variant: _variant,
        volumeMl: widget.item.pricingMode == 'per_50ml'
            ? int.parse(_volume.text.trim())
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.item.name,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.item.price.toStringAsFixed(2)} €${widget.item.pricingMode == 'per_50ml' ? ' / 50 мл' : ''}',
              style: const TextStyle(color: AppColors.secondaryText),
            ),
            if (widget.item.variants.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                widget.mandatoryVariant ? 'Выберите размер' : 'Вариант',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (!widget.mandatoryVariant)
                    ChoiceChip(
                      label: const Text('Без варианта'),
                      selected: _variant == null,
                      onSelected: (_) => setState(() => _variant = null),
                    ),
                  for (final variant in widget.item.variants)
                    ChoiceChip(
                      label: Text(
                        variant.priceOverride == null
                            ? variant.name
                            : '${variant.name} · ${variant.priceOverride!.toStringAsFixed(2)} €',
                      ),
                      selected: _variant?.id == variant.id,
                      onSelected: (_) => setState(() {
                        _variant = variant;
                        _variantError = false;
                      }),
                    ),
                ],
              ),
              if (_variantError)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Выберите размер.'),
                ),
            ],
            if (widget.mandatoryVariant && widget.item.variants.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('Для позиции не настроены варианты размера.'),
              ),
            if (widget.item.pricingMode == 'per_50ml') ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _volume,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Объём одной порции, мл',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final volume = int.tryParse((value ?? '').trim());
                  return volume == null || volume <= 0
                      ? 'Введите объём больше 0 мл'
                      : null;
                },
              ),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: widget.mandatoryVariant && widget.item.variants.isEmpty
                  ? null
                  : _submit,
              icon: const Icon(Icons.add),
              label: const Text('Добавить в чек'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CustomBillItemDialog extends StatefulWidget {
  const _CustomBillItemDialog();

  @override
  State<_CustomBillItemDialog> createState() => _CustomBillItemDialogState();
}

class _CustomBillItemDialogState extends State<_CustomBillItemDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _price = TextEditingController();
  String _station = 'kitchen';
  bool _submitting = false;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    final success = await context.read<BillProvider>().addCustomItem(
      name: _name.text.trim(),
      price: double.parse(_price.text.replaceAll(',', '.')),
      quantity: 1,
      station: _station,
    );
    if (!mounted) return;
    if (success) {
      Navigator.pop(context, true);
    } else {
      setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Своя позиция'),
    content: Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _name,
            autofocus: true,
            maxLength: 150,
            decoration: const InputDecoration(labelText: 'Название'),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Введите название позиции'
                : null,
          ),
          TextFormField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Цена, €'),
            validator: (value) {
              final normalized = (value ?? '').replaceAll(',', '.');
              final price = double.tryParse(normalized);
              return price == null ||
                      price < 0 ||
                      (normalized.contains('.') &&
                          normalized.split('.').last.length > 2)
                  ? 'Введите корректную цену (до 2 знаков)'
                  : null;
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _station,
            decoration: const InputDecoration(labelText: 'Станция'),
            items: const [
              DropdownMenuItem(value: 'kitchen', child: Text('Кухня')),
              DropdownMenuItem(value: 'bar', child: Text('Бар')),
            ],
            onChanged: (value) => setState(() => _station = value ?? 'kitchen'),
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
    actions: [
      TextButton(
        onPressed: _submitting ? null : () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
      FilledButton(
        onPressed: _submitting ? null : _submit,
        child: _submitting
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Добавить'),
      ),
    ],
  );
}
