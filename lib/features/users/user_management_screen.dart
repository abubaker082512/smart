import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../models/pos_models.dart';
import '../../providers/pos_providers.dart';

class UserManagementScreen extends ConsumerWidget {
  const UserManagementScreen({super.key});

  Future<void> _editUserDialog(
    BuildContext context,
    WidgetRef ref, {
    PosUser? existing,
  }) async {
    final usernameCtrl = TextEditingController(text: existing?.username ?? '');
    final nameCtrl = TextEditingController(text: existing?.displayName ?? '');
    final passCtrl = TextEditingController(text: existing?.password ?? '');
    PosUserRole role = existing?.role ?? PosUserRole.cashier;
    bool isActive = existing?.isActive ?? true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Add POS User' : 'Edit ${existing.username}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Display Name *',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: usernameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Username *',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: passCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Password *',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<PosUserRole>(
                  initialValue: role,
                  decoration: const InputDecoration(
                    labelText: 'Role',
                    border: OutlineInputBorder(),
                  ),
                  items: PosUserRole.values
                      .map((r) => DropdownMenuItem(
                            value: r,
                            child: Text(r.label),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => role = v);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Account Active'),
                  value: isActive,
                  onChanged: (v) => setState(() => isActive = v),
                ),
              ],
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  await ref
                      .read(posDatabaseProvider)
                      .deletePosUser(existing.id);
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
                final u = usernameCtrl.text.trim();
                final d = nameCtrl.text.trim();
                final p = passCtrl.text;
                if (u.isEmpty || d.isEmpty || p.isEmpty) return;
                final user = PosUser(
                  id: existing?.id ?? const Uuid().v4(),
                  username: u,
                  password: p,
                  displayName: d,
                  role: role,
                  isActive: isActive,
                  updatedAt: DateTime.now(),
                );
                await ref.read(posDatabaseProvider).savePosUser(user);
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
    final usersAsync = ref.watch(posUsersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Manage POS Users')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editUserDialog(context, ref),
        icon: const Icon(Icons.person_add),
        label: const Text('Add User'),
      ),
      body: usersAsync.when(
        data: (users) {
          if (users.isEmpty) {
            return const Center(child: Text('No users configured'));
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
            itemCount: users.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (ctx, i) {
              final u = users[i];
              final roleColor = switch (u.role) {
                PosUserRole.owner => const Color(0xFFD9480F),
                PosUserRole.manager => const Color(0xFF2563EB),
                PosUserRole.cashier => const Color(0xFF059669),
              };
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: roleColor,
                    foregroundColor: Colors.white,
                    child: Text(u.role.label[0]),
                  ),
                  title: Text(
                    '${u.displayName} (@${u.username})',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${u.role.label} • ${u.isActive ? 'Active' : 'Disabled'}',
                  ),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _editUserDialog(context, ref, existing: u),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }
}
