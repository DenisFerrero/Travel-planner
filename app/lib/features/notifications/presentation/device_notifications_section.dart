import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../application/device_notifications.dart';
import '../application/push_notifications.dart';
import '../device/device_state.dart';

/// Scelte delle notifiche sul dispositivo, nell'account: notifiche del gruppo per push (app Android e browser),
/// promemoria (solo nell'app per Android).
class DeviceNotificationsSection extends ConsumerWidget {
  const DeviceNotificationsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phone = ref.watch(deviceNotificationsSupportedProvider);
    final push = ref.watch(pushNotificationsProvider);
    if (!phone && !push.available) return const SizedBox.shrink();
    final view = ref.watch(deviceNotificationsProvider);
    final controller = ref.read(deviceNotificationsProvider.notifier);
    final settings = view.settings;
    final textTheme = Theme.of(context).textTheme;

    Widget warning(String text, String action, Key key, VoidCallback onPressed) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(Icons.info_outline, size: 20, color: AppColors.attention),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: textTheme.bodySmall)),
          const SizedBox(width: 8),
          TextButton(key: key, onPressed: onPressed, child: Text(action)),
        ],
      ),
    );

    return Column(
      key: const Key('device-notifications'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 4),
          child: Text(phone ? l10n.deviceSection : l10n.deviceSectionBrowser, style: textTheme.bodyLarge?.copyWith(color: AppColors.muted)),
        ),
        SwitchListTile(
          key: const Key('device-group'),
          contentPadding: EdgeInsets.zero,
          value: push.supported && push.enabled,
          onChanged: push.ready && push.supported ? ref.read(pushNotificationsProvider.notifier).setEnabled : null,
          title: Text(l10n.deviceGroupTitle),
          subtitle: Text(!push.ready || push.supported ? (phone ? l10n.deviceGroupBody : l10n.browserGroupBody) : l10n.pushUnavailable),
        ),
        if (!phone && push.enabled && push.refused)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Icon(Icons.info_outline, size: 20, color: AppColors.attention),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(l10n.pushRefused, key: const Key('push-refused'), style: textTheme.bodySmall),
                ),
              ],
            ),
          ),
        if (phone) ...[
          SwitchListTile(
            key: const Key('device-reminders'),
            contentPadding: EdgeInsets.zero,
            value: settings.remindersEnabled,
            onChanged: view.ready ? controller.setReminders : null,
            title: Text(l10n.deviceRemindersTitle),
            subtitle: Text(l10n.deviceRemindersBody),
          ),
          if (settings.remindersEnabled)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                runSpacing: 8,
                children: [
                  Text(l10n.deviceLead, style: textTheme.bodyMedium),
                  SegmentedButton<int>(
                    key: const Key('device-lead'),
                    showSelectedIcon: false,
                    style: const ButtonStyle(visualDensity: VisualDensity.compact),
                    segments: [for (final m in reminderLeadChoices) ButtonSegment(value: m, label: Text(l10n.deviceLeadMinutes(m)))],
                    selected: {settings.leadMinutes},
                    onSelectionChanged: (s) => controller.setLead(s.single),
                  ),
                ],
              ),
            ),
          if ((settings.remindersEnabled || push.enabled) && !view.allowed)
            warning(l10n.devicePermissionDenied, l10n.devicePermissionAllow, const Key('device-allow'), controller.requestPermission),
          if (settings.remindersEnabled && view.allowed && !view.exactAllowed)
            warning(l10n.deviceExactDenied, l10n.deviceExactAllow, const Key('device-exact'), controller.requestExactAlarms),
        ],
      ],
    );
  }
}
