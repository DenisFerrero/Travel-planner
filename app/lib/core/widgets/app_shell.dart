import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../../features/auth/application/auth_controller.dart';
import '../../features/notifications/application/unread_notifications.dart';
import '../../features/trips/presentation/offline_bar.dart';
import '../theme/app_theme.dart';

class _Destination {
  const _Destination(this.path, this.label, this.icon, this.selectedIcon, {this.badge = 0, String? match}) : match = match ?? path;

  final String path;

  /// Inizio dei percorsi in cui la voce resta selezionata (es. "/admin" per Utenti e Stato del sistema).
  final String match;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// Numero sul segno (es. notifiche non lette); 0 = nessun segno.
  final int badge;

  Widget iconOf(IconData data) => badge == 0
      ? Icon(data)
      : Badge(label: Text(badge > 99 ? '99+' : '$badge'), backgroundColor: AppColors.trail, textColor: AppColors.onTrail, child: Icon(data));
}

/// Navigazione principale: barra in basso su mobile, barra laterale su tablet e desktop.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final isAdmin = auth is Authenticated && auth.user.isAdmin;
    final unread = ref.watch(unreadNotificationsProvider);
    final destinations = [
      _Destination('/trips', l10n.navTrips, Icons.map_outlined, Icons.map),
      _Destination('/places', l10n.navPlaces, Icons.bookmark_border, Icons.bookmark),
      _Destination('/notifications', l10n.navNotifications, Icons.notifications_none, Icons.notifications, badge: unread),
      if (isAdmin) _Destination('/admin/users', l10n.navUsers, Icons.group_outlined, Icons.group, match: '/admin'),
      _Destination('/account', l10n.navAccount, Icons.person_outline, Icons.person),
    ];
    final selected = destinations.indexWhere((d) => location.startsWith(d.match)).clamp(0, destinations.length - 1);
    void onSelect(int index) => context.go(destinations[index].path);

    final width = MediaQuery.sizeOf(context).width;
    if (width < Breakpoints.medium) {
      return Scaffold(
        body: SafeArea(bottom: false, child: Column(children: [const OfflineBar(), Expanded(child: child)])),
        bottomNavigationBar: NavigationBar(
          selectedIndex: selected,
          onDestinationSelected: onSelect,
          destinations: [
            for (final d in destinations)
              NavigationDestination(icon: d.iconOf(d.icon), selectedIcon: d.iconOf(d.selectedIcon), label: d.label),
          ],
        ),
      );
    }

    final extended = width >= Breakpoints.expanded;
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: extended,
            minExtendedWidth: 220,
            selectedIndex: selected,
            onDestinationSelected: onSelect,
            labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.fromLTRB(8, 24, 8, 24),
              child: extended
                  ? Text('Travel Planner', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))
                  : Icon(Icons.route, color: AppColors.ink),
            ),
            destinations: [
              for (final d in destinations)
                NavigationRailDestination(icon: d.iconOf(d.icon), selectedIcon: d.iconOf(d.selectedIcon), label: Text(d.label)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: Column(children: [const OfflineBar(), Expanded(child: child)])),
        ],
      ),
    );
  }
}

/// Contenitore delle pagine interne: titolo allineato a sinistra e larghezza massima leggibile.
class PageScaffold extends StatelessWidget {
  const PageScaffold({super.key, required this.title, required this.child, this.action, this.maxContentWidth = 1020});

  final String title;
  final Widget child;
  final Widget? action;

  /// Larghezza massima di titolo e contenuto: con un elenco più stretto l'azione resta sopra il suo bordo.
  final double maxContentWidth;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final padding = compact ? 16.0 : 40.0;
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxContentWidth + padding * 2),
        child: Padding(
          padding: EdgeInsets.fromLTRB(padding, compact ? 20 : 40, padding, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(title, style: compact ? Theme.of(context).textTheme.headlineSmall : Theme.of(context).textTheme.headlineMedium),
                  ),
                  ?action,
                ],
              ),
              SizedBox(height: compact ? 16 : 28),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}
