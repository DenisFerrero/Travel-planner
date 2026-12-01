import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n.dart';
import '../../core/api/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/feedback.dart';
import '../auth/application/auth_controller.dart';
import '../home/account_deletion_dialog.dart';
import 'admin_users_repository.dart';
import 'system_status_screen.dart';

String formatLastLogin(DateTime? value) {
  if (value == null) return l10n.adminNever;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(value.day)}/${two(value.month)}/${value.year} ${two(value.hour)}:${two(value.minute)}';
}

/// Account entrati almeno una volta con Authelia. Si creano e si abilitano in lldap (pulsante in alto); qui si
/// possono bloccare, chiudendo subito le sessioni, oppure eliminare (il proprio si elimina dalla pagina Account).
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

  Future<void> _delete(BuildContext context, WidgetRef ref, AdminUser user) async {
    if (!await showAccountDeletionDialog(context, userId: user.id)) return;
    ref.invalidate(adminUsersProvider);
    if (context.mounted) showMessage(context, l10n.accountDeleted(user.displayName));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(adminUsersProvider);
    final auth = ref.watch(authControllerProvider);
    final currentUserId = auth is Authenticated ? auth.user.id : null;
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;

    final manageUrl = users.value?.manageUrl;
    void manage() => launchUrl(Uri.parse(manageUrl!), webOnlyWindowName: '_blank');

    return PageScaffold(
      title: l10n.navUsers,
      action: manageUrl == null
          ? null
          : compact
              ? IconButton.filled(tooltip: l10n.adminManageUsers, onPressed: manage, icon: const Icon(Icons.manage_accounts))
              : FilledButton.icon(onPressed: manage, icon: const Icon(Icons.open_in_new), label: Text(l10n.adminManageUsers)),
      child: users.when(
        loading: () => const Align(alignment: Alignment.topLeft, child: CircularProgressIndicator()),
        error: (error, _) => _LoadError(message: error.toString(), onRetry: () => ref.invalidate(adminUsersProvider)),
        data: (page) {
          final list = page.users;
          // Prima riga: la spiegazione; poi, su schermi larghi, l'intestazione della tabella.
          final leading = compact ? 1 : 2;
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 32),
            itemCount: list.length + leading,
            separatorBuilder: (_, index) => index == 0 ? const SizedBox(height: 16) : const Divider(),
            itemBuilder: (context, index) {
              if (index == 0) {
                return ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SystemStatusCard(),
                      const SizedBox(height: 16),
                      Text(
                        l10n.adminUsersHint(page.accessGroup, page.adminGroup),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted),
                      ),
                    ],
                  ),
                );
              }
              if (!compact && index == 1) return const _TableHeader();
              final user = list[index - leading];
              final isSelf = user.id == currentUserId;
              final toggle = Switch(
                value: user.isActive,
                onChanged: isSelf ? null : (value) => _setActive(context, ref, user, value),
              );
              final delete = isSelf
                  ? const SizedBox(width: 48)
                  : IconButton(
                      key: Key('delete-${user.id}'),
                      tooltip: l10n.accountDeleteButton,
                      onPressed: () => _delete(context, ref, user),
                      icon: Icon(Icons.person_remove_outlined, color: AppColors.muted),
                    );
              return compact
                  ? _UserTile(user: user, toggle: toggle, delete: delete)
                  : _UserRow(user: user, toggle: toggle, delete: delete);
            },
          );
        },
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
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({required this.user, required this.toggle, required this.delete});

  final AdminUser user;
  final Widget toggle;
  final Widget delete;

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
          delete,
        ],
      ),
    );
  }
}

class _UserTile extends StatelessWidget {
  const _UserTile({required this.user, required this.toggle, required this.delete});

  final AdminUser user;
  final Widget toggle;
  final Widget delete;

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
          delete,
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
        decoration: BoxDecoration(color: AppColors.highlight, borderRadius: BorderRadius.circular(4)),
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
