import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../models/pos_models.dart';
import '../../providers/pos_providers.dart';
import '../../utils/pkr_format.dart';

class MenuManagementScreen extends ConsumerWidget {
  const MenuManagementScreen({super.key});

  Future<void> _addCategoryDialog(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    final nameUrCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Category'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Category Name *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: nameUrCtrl,
              textDirection: TextDirection.rtl,
              decoration: const InputDecoration(
                labelText: 'Urdu Name (اردو نام - optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              final cat = Category(
                id: const Uuid().v4(),
                name: name,
                nameUr: nameUrCtrl.text.trim(),
                updatedAt: DateTime.now(),
              );
              await ref.read(posDatabaseProvider).saveCategory(cat);
              ref.read(dataRefreshTickProvider.notifier).bump();
              ref.read(syncServiceProvider).flushOutbox();
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _editItemDialog(
    BuildContext context,
    WidgetRef ref, {
    MenuItem? existing,
    required List<Category> categories,
  }) async {
    if (categories.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please create a Category first.')),
      );
      return;
    }

    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final nameUrCtrl = TextEditingController(text: existing?.nameUr ?? '');
    final priceCtrl = TextEditingController(
      text: existing != null ? '${existing.basePricePkr}' : '',
    );
    String selectedCatId = existing?.categoryId ?? categories.first.id;
    bool isAvailable = existing?.isAvailable ?? true;
    final variants = List<ItemVariant>.from(existing?.variants ?? []);
    final itemId = existing?.id ?? const Uuid().v4();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Add Menu Item' : 'Edit Menu Item'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedCatId,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: categories
                      .map((c) =>
                          DropdownMenuItem(value: c.id, child: Text(c.name)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => selectedCatId = v);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Item Name *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameUrCtrl,
                  textDirection: TextDirection.rtl,
                  decoration: const InputDecoration(
                    labelText: 'Urdu Name (اردو نام - optional)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Base Price (PKR) *'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Available for Sale'),
                  value: isAvailable,
                  onChanged: (v) => setState(() => isAvailable = v),
                ),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Variants (Optional)',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        final vNameCtrl = TextEditingController();
                        final vNameUrCtrl = TextEditingController();
                        final vPriceCtrl = TextEditingController();
                        final added = await showDialog<ItemVariant>(
                          context: ctx,
                          builder: (vCtx) => AlertDialog(
                            title: const Text('Add Variant'),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextField(
                                  controller: vNameCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Variant (e.g., Large)',
                                  ),
                                ),
                                TextField(
                                  controller: vNameUrCtrl,
                                  textDirection: TextDirection.rtl,
                                  decoration: const InputDecoration(
                                    labelText: 'Urdu (اردو - optional)',
                                  ),
                                ),
                                TextField(
                                  controller: vPriceCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Price (PKR)',
                                  ),
                                ),
                              ],
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(vCtx).pop(),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () {
                                  final n = vNameCtrl.text.trim();
                                  final p = int.tryParse(vPriceCtrl.text.trim());
                                  if (n.isEmpty || p == null || p <= 0) return;
                                  Navigator.of(vCtx).pop(ItemVariant(
                                    id: const Uuid().v4(),
                                    menuItemId: itemId,
                                    name: n,
                                    nameUr: vNameUrCtrl.text.trim(),
                                    pricePkr: p,
                                    updatedAt: DateTime.now(),
                                  ));
                                },
                                child: const Text('Add'),
                              ),
                            ],
                          ),
                        );
                        if (added != null) {
                          setState(() => variants.add(added));
                        }
                      },
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add'),
                    ),
                  ],
                ),
                ...variants.asMap().entries.map((entry) {
                  final v = entry.value;
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(v.name),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(formatPkr(v.pricePkr)),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, size: 18),
                          onPressed: () =>
                              setState(() => variants.removeAt(entry.key)),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  await ref
                      .read(posDatabaseProvider)
                      .deleteMenuItem(existing.id);
                  ref.read(dataRefreshTickProvider.notifier).bump();
                  ref.read(syncServiceProvider).flushOutbox();
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Delete'),
              ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                final basePrice = int.tryParse(priceCtrl.text.trim()) ?? 0;
                if (name.isEmpty || basePrice <= 0) return;
                final item = MenuItem(
                  id: itemId,
                  categoryId: selectedCatId,
                  name: name,
                  nameUr: nameUrCtrl.text.trim(),
                  basePricePkr: basePrice,
                  isAvailable: isAvailable,
                  updatedAt: DateTime.now(),
                  variants: variants,
                );
                await ref.read(posDatabaseProvider).saveMenuItem(item);
                ref.read(dataRefreshTickProvider.notifier).bump();
                ref.read(syncServiceProvider).flushOutbox();
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(settingsProvider).value ?? const AppSettings();
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final itemsAsync = ref.watch(menuItemsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Menu & Inventory'),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await ref.read(posDatabaseProvider).loadMadinaWeeklyMenu();
              ref.read(dataRefreshTickProvider.notifier).bump();
              ref.read(syncServiceProvider).flushOutbox();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Loaded Madina Weekly Menu (Mon–Sat)'),
                  ),
                );
              }
            },
            icon: const Icon(Icons.restaurant_menu),
            label: const Text('Weekly Menu'),
          ),
          TextButton.icon(
            onPressed: () => _addCategoryDialog(context, ref),
            icon: const Icon(Icons.create_new_folder_outlined),
            label: const Text('Category'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () =>
            _editItemDialog(context, ref, categories: categories),
        icon: const Icon(Icons.add),
        label: const Text('Add Item'),
      ),
      body: Column(
        children: [
          SwitchListTile(
            title: const Text(
              'Track Inventory',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              settings.trackInventoryEnabled
                  ? 'Inventory tracking is ON'
                  : 'Track No Inventory (OFF) — sell freely without stock counts',
            ),
            value: settings.trackInventoryEnabled,
            onChanged: (val) async {
              await ref.read(posDatabaseProvider).saveSettings(
                    settings.copyWith(trackInventoryEnabled: val),
                  );
              ref.read(dataRefreshTickProvider.notifier).bump();
            },
          ),
          const Divider(height: 1),
          Expanded(
            child: itemsAsync.when(
              data: (items) {
                if (items.isEmpty) {
                  return const Center(child: Text('No menu items yet'));
                }
                return ListView.separated(
                  padding: const EdgeInsets.only(
                      left: 12, right: 12, top: 8, bottom: 80),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (ctx, i) {
                    final item = items[i];
                    final catName = categories
                            .where((c) => c.id == item.categoryId)
                            .firstOrNull
                            ?.name ??
                        '';
                    return Card(
                      child: ListTile(
                        title: Text(
                          item.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '$catName  •  ${formatPkr(item.basePricePkr)}'
                          '${item.variants.isNotEmpty ? ' (${item.variants.length} variants)' : ''}',
                        ),
                        trailing: Switch(
                          value: item.isAvailable,
                          onChanged: (v) async {
                            await ref
                                .read(posDatabaseProvider)
                                .toggleItemAvailability(item.id, v);
                            ref.read(dataRefreshTickProvider.notifier).bump();
                            ref.read(syncServiceProvider).flushOutbox();
                          },
                        ),
                        onTap: () => _editItemDialog(
                          context,
                          ref,
                          existing: item,
                          categories: categories,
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
        ],
      ),
    );
  }
}
