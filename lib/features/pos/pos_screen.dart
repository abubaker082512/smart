import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/pos_models.dart';
import '../../providers/pos_providers.dart';
import '../../utils/bilingual_labels.dart';
import '../../utils/pkr_format.dart';
import 'checkout_sheet.dart';

class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> {
  String? _selectedCategoryId;
  String _searchQuery = '';

  static const _palette = [
    Color(0xFFEA580C), // Burnt Orange
    Color(0xFF059669), // Emerald
    Color(0xFF2563EB), // Royal Blue
    Color(0xFFD97706), // Amber
    Color(0xFF7C3AED), // Violet
    Color(0xFFDB2777), // Rose
  ];

  Color _categoryColor(String categoryId, List<Category> categories) {
    final idx = categories.indexWhere((c) => c.id == categoryId);
    if (idx < 0) return _palette[0];
    return _palette[idx % _palette.length];
  }

  Future<void> _onTapItem(MenuItem item) async {
    if (!item.isAvailable) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${item.name} is marked Out of Stock')),
      );
      return;
    }

    if (item.variants.isEmpty) {
      ref.read(cartProvider.notifier).addItem(item);
      return;
    }

    final variant = await showDialog<ItemVariant>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(item.name),
        children: item.variants
            .map((v) => SimpleDialogOption(
                  onPressed: () => Navigator.of(ctx).pop(v),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          v.bilingualName,
                          style: const TextStyle(fontSize: 15),
                        ),
                      ),
                      Text(
                        formatPkr(v.pricePkr),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ))
            .toList(),
      ),
    );
    if (variant != null) {
      ref.read(cartProvider.notifier).addItem(item, variant: variant);
    }
  }

  void _openCartReview(AppSettings settings) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final cart = ref.watch(cartProvider);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        BilingualLabels.currentOrder,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      TextButton(
                        onPressed: () {
                          ref.read(cartProvider.notifier).clear();
                          Navigator.of(ctx).pop();
                        },
                        child: const Text(BilingualLabels.clear),
                      ),
                    ],
                  ),
                  const Divider(),
                  if (cart.lines.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Cart is empty'),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: cart.lines.length,
                        itemBuilder: (_, i) {
                          final line = cart.lines[i];
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(line.displayName),
                            subtitle: Text(
                              '${formatPkr(line.unitPricePkr)} x ${line.qty} = ${formatPkr(line.lineTotalPkr)}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.remove_circle_outline),
                                  onPressed: () => ref
                                      .read(cartProvider.notifier)
                                      .updateQty(i, -1),
                                ),
                                Text('${line.qty}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                IconButton(
                                  icon: const Icon(Icons.add_circle_outline),
                                  onPressed: () => ref
                                      .read(cartProvider.notifier)
                                      .updateQty(i, 1),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: cart.lines.isEmpty
                          ? null
                          : () {
                              Navigator.of(ctx).pop();
                              _openCheckout(settings);
                            },
                      child: Text(
                        'Proceed to Checkout (${formatPkr(cart.subtotalPkr)})',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openCheckout(AppSettings settings) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => CheckoutSheet(settings: settings),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesProvider);
    final itemsAsync = ref.watch(menuItemsProvider);
    final settingsAsync = ref.watch(settingsProvider);
    final cart = ref.watch(cartProvider);

    final settings = settingsAsync.value ?? const AppSettings();
    final categories = categoriesAsync.value ?? const <Category>[];
    final isWide = MediaQuery.of(context).size.width >= 900;

    final menuPane = Container(
      color: const Color(0xFFF3F4F6),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: TextField(
              decoration: InputDecoration(
                hintText: BilingualLabels.searchMenu,
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.white,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
              onChanged: (v) => setState(() => _searchQuery = v),
            ),
          ),
          categoriesAsync.when(
            data: (cats) => SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text(BilingualLabels.allCategories),
                      selected: _selectedCategoryId == null,
                      selectedColor: const Color(0xFF1A1A2E),
                      labelStyle: TextStyle(
                        color: _selectedCategoryId == null
                            ? Colors.white
                            : Colors.black87,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) =>
                          setState(() => _selectedCategoryId = null),
                    ),
                  ),
                  ...cats.map((c) {
                    final color = _categoryColor(c.id, cats);
                    final isSelected = _selectedCategoryId == c.id;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(c.bilingualName),
                        selected: isSelected,
                        selectedColor: color,
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.white : Colors.black87,
                          fontWeight: FontWeight.w600,
                        ),
                        onSelected: (_) =>
                            setState(() => _selectedCategoryId = c.id),
                      ),
                    );
                  }),
                ],
              ),
            ),
            loading: () => const SizedBox(height: 46),
            error: (e, _) => const SizedBox.shrink(),
          ),
          Expanded(
            child: itemsAsync.when(
              data: (items) {
                final filtered = items.where((item) {
                  final matchesCat = _selectedCategoryId == null ||
                      item.categoryId == _selectedCategoryId;
                  final matchesSearch = _searchQuery.trim().isEmpty ||
                      item.name
                          .toLowerCase()
                          .contains(_searchQuery.trim().toLowerCase());
                  return matchesCat && matchesSearch;
                }).toList();

                if (filtered.isEmpty) {
                  return const Center(child: Text('No menu items found'));
                }

                return GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 210,
                    mainAxisExtent: 122,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final item = filtered[i];
                    final accent = _categoryColor(item.categoryId, categories);
                    return Material(
                      color: item.isAvailable
                          ? Colors.white
                          : Colors.grey.shade200,
                      elevation: item.isAvailable ? 1.5 : 0,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _onTapItem(item),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              height: 5,
                              color: item.isAvailable ? accent : Colors.grey,
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                            color: item.isAvailable
                                                ? const Color(0xFF111827)
                                                : Colors.grey.shade600,
                                          ),
                                        ),
                                        if (item.effectiveNameUr.isNotEmpty)
                                          Text(
                                            item.effectiveNameUr,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textDirection: TextDirection.rtl,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: item.isAvailable
                                                  ? accent
                                                  : Colors.grey.shade500,
                                            ),
                                          ),
                                      ],
                                    ),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: item.isAvailable
                                                ? accent.withValues(alpha: 0.12)
                                                : Colors.grey.shade300,
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            item.variants.isNotEmpty
                                                ? '${formatPkr(item.variants.first.pricePkr)}+'
                                                : formatPkr(item.basePricePkr),
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                              color: item.isAvailable
                                                  ? accent
                                                  : Colors.grey.shade700,
                                            ),
                                          ),
                                        ),
                                        if (!item.isAvailable)
                                          const Text(
                                            'OUT',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: Colors.red,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          )
                                        else if (item.variants.isNotEmpty)
                                          Icon(Icons.tune,
                                              size: 16, color: accent),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
            ),
          ),
          if (!isWide && cart.lines.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: const BoxDecoration(
                color: Color(0xFF1A1A2E),
                boxShadow: [
                  BoxShadow(blurRadius: 8, color: Colors.black26),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => _openCartReview(settings),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${cart.itemCount} items  •  ${BilingualLabels.tapToEdit}',
                            style: const TextStyle(
                                fontSize: 12, color: Colors.white70),
                          ),
                          Text(
                            formatPkr(cart.subtotalPkr),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFFF922B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD9480F),
                    ),
                    onPressed: () => _openCheckout(settings),
                    icon: const Icon(Icons.payment),
                    label: const Text(BilingualLabels.checkout),
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    if (!isWide) return menuPane;

    return Row(
      children: [
        Expanded(flex: 3, child: menuPane),
        Container(
          width: 340,
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border(left: BorderSide(color: Colors.grey.shade300)),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                color: const Color(0xFF1A1A2E),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${BilingualLabels.currentOrder} (${cart.itemCount})',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                      ),
                    ),
                    if (cart.lines.isNotEmpty)
                      TextButton(
                        onPressed: () => ref.read(cartProvider.notifier).clear(),
                        child: const Text(BilingualLabels.clear,
                            style: TextStyle(color: Color(0xFFFF922B))),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: cart.lines.isEmpty
                    ? const Center(
                        child: Text(
                          BilingualLabels.tapToAdd,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.black45),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: cart.lines.length,
                        separatorBuilder: (_, _) => const Divider(height: 12),
                        itemBuilder: (_, i) {
                          final line = cart.lines[i];
                          return Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(line.displayName,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600)),
                                    Text(
                                      '${formatPkr(line.unitPricePkr)} x ${line.qty} = ${formatPkr(line.lineTotalPkr)}',
                                      style: const TextStyle(
                                          fontSize: 12, color: Colors.black54),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.remove_circle_outline,
                                    size: 20),
                                onPressed: () => ref
                                    .read(cartProvider.notifier)
                                    .updateQty(i, -1),
                              ),
                              Text('${line.qty}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              IconButton(
                                icon: const Icon(Icons.add_circle_outline,
                                    size: 20),
                                onPressed: () => ref
                                    .read(cartProvider.notifier)
                                    .updateQty(i, 1),
                              ),
                            ],
                          );
                        },
                      ),
              ),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  border: Border(top: BorderSide(color: Colors.grey.shade300)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(BilingualLabels.subtotal,
                            style: TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                          formatPkr(cart.subtotalPkr),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFD9480F),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFD9480F),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: cart.lines.isEmpty
                          ? null
                          : () => _openCheckout(settings),
                      icon: const Icon(Icons.payment),
                      label: const Text(BilingualLabels.proceedCheckout),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
