import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/admin/admin_users_screen.dart';
import '../features/admin/system_status_screen.dart';
import '../features/auth/application/auth_controller.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/home/account_screen.dart';
import '../features/notifications/presentation/notifications_screen.dart';
import '../features/places/presentation/places_screen.dart';
import '../features/server/server_screen.dart';
import '../features/trips/presentation/trip_screen.dart';
import '../features/trips/presentation/trips_screen.dart';
import 'server/server_controller.dart';
import 'theme/app_theme.dart';
import 'widgets/app_shell.dart';

final routerProvider = Provider<GoRouter>((ref) {
  // Ponte tra lo stato Riverpod e go_router: ogni cambio di sessione rivaluta il redirect.
  final authChanges = ValueNotifier<AuthState>(ref.read(authControllerProvider));
  ref.listen(authControllerProvider, (_, next) => authChanges.value = next);
  ref.onDispose(authChanges.dispose);

  return GoRouter(
    initialLocation: '/trips',
    refreshListenable: authChanges,
    redirect: (context, state) {
      final auth = authChanges.value;
      final path = state.matchedLocation;
      // Scelta del server: solo nell'app Android, anche prima dell'accesso.
      final serverChoice = path == '/server' && ref.read(serverChoiceSupportedProvider);
      return switch (auth) {
        NeedsServer() => path == '/server' ? null : '/server',
        AuthRestoring() => path == '/splash' ? null : '/splash',
        Unauthenticated() => path == '/login' || serverChoice ? null : '/login',
        Authenticated() when path == '/server' => serverChoice ? null : '/trips',
        Authenticated() when path == '/login' || path == '/splash' => '/trips',
        Authenticated(:final user) when path.startsWith('/admin') && !user.isAdmin => '/trips',
        Authenticated() => null,
      };
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const _SplashScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/server', builder: (_, _) => const ServerScreen()),
      ShellRoute(
        builder: (context, state, child) => AppShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(path: '/trips', builder: (_, _) => const TripsScreen()),
          GoRoute(
            path: '/trips/:id',
            builder: (_, state) => TripScreen(
              key: ValueKey(state.uri.toString()),
              tripId: state.pathParameters['id']!,
              initialSection: TripSection.values.where((s) => s.name == state.uri.queryParameters['section']).firstOrNull,
              initialDate: state.uri.queryParameters['date'],
            ),
          ),
          GoRoute(path: '/places', builder: (_, _) => const PlacesScreen()),
          GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),
          GoRoute(path: '/admin/users', builder: (_, _) => const AdminUsersScreen()),
          GoRoute(path: '/admin/status', builder: (_, _) => const SystemStatusScreen()),
          GoRoute(path: '/account', builder: (_, _) => const AccountScreen()),
        ],
      ),
    ],
  );
});

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.inkFill,
      body: Center(child: CircularProgressIndicator(color: AppColors.trail)),
    );
  }
}
