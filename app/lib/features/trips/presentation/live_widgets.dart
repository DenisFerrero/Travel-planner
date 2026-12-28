import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../data/trip_models.dart';
import '../data/trip_realtime.dart';

/// Colore stabile di un partecipante (stesso colore in testata, elenco giornate e striscia).
Color memberColor(Trip trip, String userId) {
  const palette = [AppColors.waterFill, Color(0xFF2A5059), Color(0xFF8C5E14), Color(0xFF5A6B91)];
  final index = trip.members.indexWhere((m) => m.userId == userId);
  return palette[(index < 0 ? 0 : index) % palette.length];
}

String _initials(Trip trip, Viewer viewer) {
  for (final m in trip.members) {
    if (m.userId == viewer.userId) return m.initials;
  }
  final name = viewer.displayName.trim();
  return name.isEmpty ? '?' : name[0].toUpperCase();
}

/// Dove sta guardando un altro partecipante, es. "sta guardando il giorno 2 (sab 11 apr)".
String viewerWhere(Trip trip, Viewer viewer) {
  final index = trip.days.indexWhere((d) => d.id == viewer.dayId);
  if (index < 0) return l10n.liveInTrip(viewer.displayName);
  return l10n.liveViewingDay(viewer.displayName, index + 1, Fmt.shortDate(trip.days[index].date));
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.label, required this.color, required this.radius, this.online = false, this.faded = false});

  final String label;
  final Color color;
  final double radius;
  final bool online;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final ring = online ? 3.0 : 2.0;
    final initials = Text(
      label,
      style: TextStyle(color: faded ? AppColors.muted : Colors.white, fontSize: radius * 0.75, fontWeight: FontWeight.w800),
    );
    return CircleAvatar(
      radius: radius + ring,
      backgroundColor: online ? AppColors.trail : AppColors.paper,
      child: CircleAvatar(
        radius: radius + (online ? 1 : 0),
        backgroundColor: AppColors.paper,
        child: CircleAvatar(
          radius: radius,
          backgroundColor: color,
          // Non collegato: fondo tenue e solo il bordo del suo colore, con le iniziali ancora leggibili.
          child: faded ? CircleAvatar(radius: radius - 2, backgroundColor: AppColors.tint, child: initials) : initials,
        ),
      ),
    );
  }
}

/// Partecipanti del viaggio: chi è collegato ora ha l'anello giallo e il suggerimento dice quale giornata guarda.
class PresenceAvatars extends StatelessWidget {
  const PresenceAvatars({super.key, required this.trip, required this.viewers, required this.me});

  final Trip trip;
  final List<Viewer> viewers;
  final String? me;

  @override
  Widget build(BuildContext context) {
    final online = {for (final v in viewers) v.userId: v};
    // Prima chi è collegato, poi gli altri; l'utente corrente non serve vederlo.
    final members = [
      for (final m in trip.members) if (m.userId != me && online.containsKey(m.userId)) m,
      for (final m in trip.members) if (m.userId != me && !online.containsKey(m.userId)) m,
    ];
    final shown = members.take(4).toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      width: 30.0 * shown.length + 10,
      height: 40,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: i * 30.0,
              top: online.containsKey(shown[i].userId) ? 0 : 1,
              child: Tooltip(
                message: switch (online[shown[i].userId]) {
                  final v? => viewerWhere(trip, v),
                  null => l10n.liveNotConnected(shown[i].displayName),
                },
                child: _Avatar(
                  label: shown[i].initials,
                  color: memberColor(trip, shown[i].userId),
                  radius: 16,
                  online: online.containsKey(shown[i].userId),
                  faded: !online.containsKey(shown[i].userId),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Piccole iniziali di chi sta guardando una giornata (elenco e striscia delle giornate).
class DayViewers extends StatelessWidget {
  const DayViewers({super.key, required this.trip, required this.viewers, this.radius = 10, this.message});

  final Trip trip;
  final List<Viewer> viewers;
  final double radius;

  /// Suggerimento al passaggio; nullo = i nomi.
  final String? message;

  @override
  Widget build(BuildContext context) {
    if (viewers.isEmpty) return const SizedBox.shrink();
    final shown = viewers.take(3).toList();
    final step = radius * 1.5;
    final size = (radius + 2) * 2;
    return Tooltip(
      message: message ?? shown.map((v) => v.displayName).join(', '),
      child: SizedBox(
        width: size + step * (shown.length - 1),
        height: size,
        child: Stack(
          children: [
            for (var i = 0; i < shown.length; i++)
              Positioned(
                left: i * step,
                child: CircleAvatar(
                  radius: radius + 2,
                  backgroundColor: AppColors.trail,
                  child: CircleAvatar(
                    radius: radius,
                    backgroundColor: memberColor(trip, shown[i].userId),
                    child: Text(_initials(trip, shown[i]), style: TextStyle(color: Colors.white, fontSize: radius * 0.8, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Stato degli aggiornamenti dal vivo, solo quando qualcosa non va.
class LiveStatusChip extends StatelessWidget {
  const LiveStatusChip({super.key, required this.status});

  final RealtimeStatus status;

  @override
  Widget build(BuildContext context) => switch (status) {
        RealtimeStatus.reconnecting => InfoChip(icon: Icons.sync, label: l10n.liveReconnecting),
        RealtimeStatus.offline => Tooltip(
            message: l10n.liveOffHint,
            child: InfoChip(icon: Icons.cloud_off_outlined, label: l10n.liveOff),
          ),
        _ => const SizedBox.shrink(),
      };
}
