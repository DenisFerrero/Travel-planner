import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/api/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_shell.dart';
import '../auth/application/auth_controller.dart';
import 'admin_users_repository.dart';

String formatLastLogin(DateTime? value) {
  if (value == null) return l10n.adminNever;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(value.day)}/${two(value.month)}/${value.year} ${two(value.hour)}:${two(value.minute)}';
}

class AdminUsersScreen extends ConsumerWidget {
  const AdminUsersScreen({super.key});

  Future<void> _setActive(BuildContext context, WidgetRef ref, AdminUser user, bool isActive) async {
    try {
      await ref.read(adminUsersRepositoryProvider).setActive(user.id, isActive);
      ref.invalidate(adminUsersProvider);
    } on ApiException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(adminUsersProvider);
    final auth = ref.watch(authControllerProvider);
    final currentUserId = auth is Authenticated ? auth.user.id : null;
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;

    return PageScaffold(
      title: l10n.navUsers,
      action: compact
          ? IconButton.filled(
              tooltip: l10n.adminAddUser,
              onPressed: () => showAddUserDialog(context),
              icon: const Icon(Icons.person_add_alt_1),
            )
          : FilledButton.icon(
              onPressed: () => showAddUserDialog(context),
              icon: const Icon(Icons.person_add_alt_1),
              label: Text(l10n.adminAddUser),
            ),
      child: users.when(
        loading: () => const Align(alignment: Alignment.topLeft, child: CircularProgressIndicator()),
        error: (error, _) => _LoadError(message: error.toString(), onRetry: () => ref.invalidate(adminUsersProvider)),
        data: (list) => ListView.separated(
          padding: const EdgeInsets.only(bottom: 32),
          itemCount: list.length + (compact ? 0 : 1),
          separatorBuilder: (_, _) => const Divider(),
          itemBuilder: (context, index) {
            if (!compact && index == 0) return const _TableHeader();
            final user = list[compact ? index : index - 1];
            final isSelf = user.id == currentUserId;
            final toggle = Switch(
              value: user.isActive,
              onChanged: isSelf ? null : (value) => _setActive(context, ref, user, value),
            );
            return compact ? _UserTile(user: user, toggle: toggle) : _UserRow(user: user, toggle: toggle);
          },
        ),
      ),
    );
  }
}

class _TableHeader extends StatelessWidget {
  const _TableHeader();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(color: AppColors.muted);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(flex: 3, child: Text(l10n.fieldName, style: style)),
          Expanded(flex: 4, child: Text(l10n.fieldEmail, style: style)),
          Expanded(flex: 2, child: Text(l10n.fieldRole, style: style)),
          Expanded(flex: 3, child: Text(l10n.adminLastLogin, style: style)),
          SizedBox(width: 72, child: Text(l10n.adminActive, style: style)),
        ],
      ),
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({required this.user, required this.toggle});

  final AdminUser user;
  final Widget toggle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final dim = user.isActive ? null : AppColors.muted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(flex: 3, child: Text(user.displayName, style: textTheme.titleMedium?.copyWith(color: dim), overflow: TextOverflow.ellipsis)),
          Expanded(flex: 4, child: Text(user.email, style: textTheme.bodyMedium?.copyWith(color: dim), overflow: TextOverflow.ellipsis)),
          Expanded(flex: 2, child: _RoleLabel(isAdmin: user.isAdmin)),
          Expanded(flex: 3, child: Text(formatLastLogin(user.lastLoginAt), style: textTheme.bodyMedium?.copyWith(color: AppColors.muted))),
          SizedBox(width: 72, child: Align(alignment: Alignment.centerLeft, child: toggle)),
        ],
      ),
    );
  }
}

class _UserTile extends StatelessWidget {
  const _UserTile({required this.user, required this.toggle});

  final AdminUser user;
  final Widget toggle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(user.displayName, style: textTheme.titleMedium, overflow: TextOverflow.ellipsis)),
                    if (user.isAdmin) ...[const SizedBox(width: 8), const _RoleLabel(isAdmin: true)],
                  ],
                ),
                Text(user.email, style: textTheme.bodyMedium, overflow: TextOverflow.ellipsis),
                Text(l10n.adminLastLoginValue(formatLastLogin(user.lastLoginAt)), style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
              ],
            ),
          ),
          toggle,
        ],
      ),
    );
  }
}

class _RoleLabel extends StatelessWidget {
  const _RoleLabel({required this.isAdmin});

  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium;
    if (!isAdmin) return Text(l10n.roleUser, style: style?.copyWith(color: AppColors.muted));
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: const Color(0xFFFBE3B0), borderRadius: BorderRadius.circular(4)),
        child: Text(l10n.roleAdmin, style: style),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.error)),
          const SizedBox(height: 12),
          TextButton(onPressed: onRetry, child: Text(l10n.commonRetry)),
        ],
      ),
    );
  }
}

Future<void> showAddUserDialog(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const AddUserDialog());

class AddUserDialog extends ConsumerStatefulWidget {
  const AddUserDialog({super.key});

  @override
  ConsumerState<AddUserDialog> createState() => _AddUserDialogState();
}

class _AddUserDialogState extends ConsumerState<AddUserDialog> {
  final _email = TextEditingController();
  final _name = TextEditingController();
  var _isAdmin = false;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(adminUsersRepositoryProvider).create(email: _email.text.trim(), displayName: _name.text.trim(), isAdmin: _isAdmin);
      ref.invalidate(adminUsersProvider);
      if (mounted) Navigator.of(context).pop();
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(l10n.adminAddUser),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.adminAddUserHint,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _email,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(labelText: l10n.fieldEmail, errorText: _error, errorMaxLines: 3),
            ),
            const SizedBox(height: 16),
            TextField(controller: _name, decoration: InputDecoration(labelText: l10n.fieldNameOptional)),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _isAdmin,
              onChanged: _busy ? null : (value) => setState(() => _isAdmin = value),
              title: Text(l10n.roleAdmin),
              subtitle: Text(l10n.adminCanManage),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(l10n.adminAddUser)),
      ],
    );
  }
}
