import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/pos_models.dart';
import '../../providers/pos_providers.dart';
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
                      Text(v.name, style: const TextStyle(fontSize: 16)),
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
                        'Current Cart',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      TextButton(
                        onPressed: () {
                          ref.read(cartProvider.notifier).clear();
                          Navigator.of(ctx).pop();
                        },
                        child: const Text('Clear'),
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

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Search menu item...',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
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
                    label: const Text('All'),
                    selected: _selectedCategoryId == null,
                    onSelected: (_) =>
                        setState(() => _selectedCategoryId = null),
                  ),
                ),
                ...cats.map((c) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(c.name),
                        selected: _selectedCategoryId == c.id,
                        onSelected: (_) =>
                            setState(() => _selectedCategoryId = c.id),
                      ),
                    )),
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
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  childAspectRatio: 1.38,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemCount: filtered.length,
                itemBuilder: (ctx, i) {
                  final item = filtered[i];
                  return Card(
                    elevation: item.isAvailable ? 2 : 0,
                    color: item.isAvailable
                        ? null
                        : Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _onTapItem(item),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              item.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                                color: item.isAvailable
                                    ? null
                                    : Colors.grey.shade600,
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  item.variants.isNotEmpty
                                      ? '${formatPkr(item.variants.first.pricePkr)}+'
                                      : formatPkr(item.basePricePkr),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: item.isAvailable
                                        ? Theme.of(context).colorScheme.primary
                                        : Colors.grey,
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
                                  const Icon(Icons.tune, size: 16),
                              ],
                            ),
                          ],
                        ),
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
        if (cart.lines.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              boxShadow: const [
                BoxShadow(blurRadius: 6, color: Colors.black12),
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
                          '${cart.itemCount} items  •  Tap to edit',
                          style: const TextStyle(fontSize: 12),
                        ),
                        Text(
                          formatPkr(cart.subtotalPkr),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => _openCheckout(settings),
                  icon: const Icon(Icons.payment),
                  label: const Text('Checkout'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
