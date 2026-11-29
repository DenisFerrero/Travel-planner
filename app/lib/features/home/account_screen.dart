import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/offline/offline_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_shell.dart';
import '../auth/application/auth_controller.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  /// Uscendo si cancellano i dati sul dispositivo: se ci sono modifiche fatte offline non ancora inviate, si chiede conferma.
  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final pending = await ref.read(offlineStoreProvider).pending();
    if (pending.isNotEmpty && context.mounted) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Uscire senza inviare le modifiche?'),
          content: Text(pending.length == 1
              ? 'C’è una modifica fatta offline non ancora inviata: uscendo andrà persa. Torna online per inviarla.'
              : 'Ci sono ${pending.length} modifiche fatte offline non ancora inviate: uscendo andranno perse. Torna online per inviarle.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Annulla')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Esci comunque'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await ref.read(authControllerProvider.notifier).logout();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    if (auth is! Authenticated) return const SizedBox.shrink();
    final user = auth.user;
    final textTheme = Theme.of(context).textTheme;

    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 110, child: Text(label, style: textTheme.bodyLarge?.copyWith(color: AppColors.muted))),
              Expanded(child: Text(value, style: textTheme.bodyLarge)),
            ],
          ),
        );

    return PageScaffold(
      title: 'Account',
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              row('Nome', user.displayName),
              const Divider(),
              row('Email', user.email),
              const Divider(),
              row('Ruolo', user.isAdmin ? 'Amministratore' : 'Utente'),
              const SizedBox(height: 32),
              OutlinedButton.icon(
                onPressed: () => _logout(context, ref),
                icon: const Icon(Icons.logout),
                label: const Text('Esci'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
