import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/server/server_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_choice.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/language.dart';
import '../auth/application/auth_controller.dart';
import '../notifications/application/device_notifications.dart';
import '../notifications/application/push_notifications.dart';
import '../notifications/presentation/device_notifications_section.dart';
import '../server/pending_changes_dialog.dart';
import '../trips/presentation/checklist_templates_view.dart';
import 'account_deletion_dialog.dart';
import 'calendar_feed_dialog.dart';
import 'home_place.dart';
import 'travel_documents.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  /// Uscendo si cancellano i dati sul dispositivo: prima si avvisa se c'è qualcosa non ancora inviato.
  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirmLosingPending(
      context,
      ref,
      title: l10n.accountLogoutPendingTitle,
      message: l10n.accountLogoutPending,
      action: l10n.accountLogoutAnyway,
    );
    if (confirmed) await ref.read(authControllerProvider.notifier).logout();
  }

  /// Eliminato l'account si esce, cancellando i dati sul dispositivo come con "Esci".
  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    if (await showAccountDeletionDialog(context)) await ref.read(authControllerProvider.notifier).logout();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    if (auth is! Authenticated) return const SizedBox.shrink();
    final user = auth.user;
    final server = ref.watch(serverProvider);
    final textTheme = Theme.of(context).textTheme;

    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: accountLabelWidth + accountLabelGap,
            child: Text(label, style: textTheme.bodyLarge?.copyWith(color: AppColors.muted)),
          ),
          Expanded(child: Text(value, style: textTheme.bodyLarge)),
        ],
      ),
    );

    return PageScaffold(
      title: l10n.navAccount,
      // Con le notifiche del telefono la pagina può superare l'altezza dello schermo.
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 32),
        child: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                row(l10n.fieldName, user.displayName),
                const Divider(),
                row(l10n.fieldEmail, user.email),
                const Divider(),
                row(l10n.fieldRole, user.isAdmin ? l10n.roleAdmin : l10n.roleUser),
                const Divider(),
                if (server != null && ref.watch(serverChoiceSupportedProvider)) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      children: [
                        SizedBox(
                          width: accountLabelWidth + accountLabelGap,
                          child: Text(l10n.accountServer, style: textTheme.bodyLarge?.copyWith(color: AppColors.muted)),
                        ),
                        Expanded(child: Text(serverLabel(server), style: textTheme.bodyLarge)),
                        TextButton(key: const Key('account-server'), onPressed: () => context.go('/server'), child: Text(l10n.serverChange)),
                      ],
                    ),
                  ),
                  const Divider(),
                ],
                const HomePlaceSection(),
                const Divider(),
                const TravelDocumentsSection(),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: accountLabelGap,
                    runSpacing: 8,
                    children: [
                      SizedBox(
                        width: accountLabelWidth,
                        child: Text(l10n.accountLanguage, style: textTheme.bodyLarge?.copyWith(color: AppColors.muted)),
                      ),
                      SegmentedButton<AppLanguage>(
                        showSelectedIcon: false,
                        // Quattro scelte: segmenti stretti, perché stiano in una riga anche sul telefono.
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                          padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6)),
                        ),
                        segments: [
                          ButtonSegment(value: AppLanguage.system, label: Text(l10n.languageSystem)),
                          // Ogni lingua è scritta in quella lingua, per ritrovarla anche se non si capisce l'altra.
                          for (final language in AppLanguage.values.skip(1)) ButtonSegment(value: language, label: Text(language.nativeName)),
                        ],
                        selected: {ref.watch(appLanguageProvider)},
                        onSelectionChanged: (s) => changeLanguage(ref, s.single),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: accountLabelGap,
                    runSpacing: 8,
                    children: [
                      SizedBox(
                        width: accountLabelWidth,
                        child: Text(l10n.accountTheme, style: textTheme.bodyLarge?.copyWith(color: AppColors.muted)),
                      ),
                      SegmentedButton<AppThemeChoice>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                          padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6)),
                        ),
                        segments: [
                          ButtonSegment(value: AppThemeChoice.system, label: Text(l10n.themeSystem)),
                          ButtonSegment(value: AppThemeChoice.light, icon: const Icon(Icons.light_mode_outlined, size: 18), label: Text(l10n.themeLight)),
                          ButtonSegment(value: AppThemeChoice.dark, icon: const Icon(Icons.dark_mode_outlined, size: 18), label: Text(l10n.themeDark)),
                        ],
                        selected: {ref.watch(appThemeProvider)},
                        onSelectionChanged: (s) => ref.read(appThemeProvider.notifier).set(s.single),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: accountLabelGap,
                    runSpacing: 8,
                    children: [
                      SizedBox(
                        width: accountLabelWidth,
                        child: Text(l10n.calendarFeedAccountLabel, style: textTheme.bodyLarge?.copyWith(color: AppColors.muted)),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => showCalendarFeedDialog(context),
                        icon: const Icon(Icons.event_repeat_outlined, size: 18),
                        label: Text(l10n.calendarFeedButton),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: accountLabelGap,
                    runSpacing: 8,
                    children: [
                      SizedBox(
                        width: accountLabelWidth,
                        child: Text(l10n.templatesAccountLabel, style: textTheme.bodyLarge?.copyWith(color: AppColors.muted)),
                      ),
                      OutlinedButton.icon(
                        key: const Key('account-templates'),
                        onPressed: () => showTemplatesSheet(context),
                        icon: const Icon(Icons.bookmarks_outlined, size: 18),
                        label: Text(l10n.templatesManageButton),
                      ),
                    ],
                  ),
                ),
                if (ref.watch(deviceNotificationsSupportedProvider) || ref.watch(pushNotificationsProvider).available)
                  ...[const Divider(), const DeviceNotificationsSection()],
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: accountLabelGap,
                    runSpacing: 8,
                    children: [
                      SizedBox(
                        width: accountLabelWidth,
                        child: Text(l10n.accountDataLabel, style: textTheme.bodyLarge?.copyWith(color: AppColors.muted)),
                      ),
                      OutlinedButton.icon(
                        key: const Key('account-export'),
                        onPressed: () => showAccountExportDialog(context, ref),
                        icon: const Icon(Icons.download_outlined, size: 18),
                        label: Text(l10n.accountExportButton),
                      ),
                      OutlinedButton.icon(
                        key: const Key('account-delete'),
                        style: OutlinedButton.styleFrom(foregroundColor: AppColors.error),
                        onPressed: () => _delete(context, ref),
                        icon: const Icon(Icons.person_remove_outlined, size: 18),
                        label: Text(l10n.accountDeleteButton),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
                OutlinedButton.icon(onPressed: () => _logout(context, ref), icon: const Icon(Icons.logout), label: Text(l10n.accountLogout)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
