import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import '../../../core/server/server_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/language.dart';
import '../application/auth_controller.dart';
import '../data/auth_models.dart';
import 'login_layout.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) => const LoginLayout(child: LoginForm());
}

/// Accesso unico con Authelia: un pulsante apre la pagina di accesso nel browser di sistema.
class LoginForm extends ConsumerStatefulWidget {
  const LoginForm({super.key});

  @override
  ConsumerState<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends ConsumerState<LoginForm> {
  var _busy = false;

  Future<void> _signIn() async {
    setState(() => _busy = true);
    try {
      await ref.read(authControllerProvider.notifier).signIn();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _message(LoginError error) => switch (error) {
        LoginError.unauthorized => l10n.loginErrorUnauthorized,
        LoginError.expired => l10n.loginErrorExpired,
        LoginError.disabled => l10n.loginErrorDisabled,
        LoginError.unavailable => l10n.loginErrorUnavailable,
        LoginError.network => l10n.loginErrorNetwork,
        LoginError.failed => l10n.loginErrorFailed,
      };

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final auth = ref.watch(authControllerProvider);
    final error = auth is Unauthenticated ? auth.error : null;
    final server = ref.watch(serverProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l10n.loginTitle, style: textTheme.headlineMedium),
        const SizedBox(height: 12),
        Text(l10n.loginHint, style: textTheme.bodyLarge?.copyWith(color: AppColors.muted)),
        const SizedBox(height: 32),
        if (error != null) ...[
          Row(
            key: const Key('login-error'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline, size: 20, color: AppColors.error),
              const SizedBox(width: 8),
              Expanded(child: Text(_message(error), style: textTheme.bodyMedium?.copyWith(color: AppColors.error))),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (auth case Unauthenticated(expired: true, :final waiting) when error == null) ...[
          Row(
            key: const Key('login-expired'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(waiting > 0 ? Icons.cloud_upload_outlined : Icons.lock_clock_outlined, size: 20, color: AppColors.water),
              const SizedBox(width: 8),
              Expanded(child: Text(waiting > 0 ? l10n.loginSessionExpiredWaiting(waiting) : l10n.loginSessionExpired, style: textTheme.bodyMedium)),
            ],
          ),
          const SizedBox(height: 16),
        ],
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const Key('login-button'),
            onPressed: _busy ? null : _signIn,
            icon: _busy
                ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : const Icon(Icons.login),
            label: Text(l10n.loginTitle),
          ),
        ),
        const SizedBox(height: 16),
        Text(l10n.loginInviteOnly, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
        if (server != null && ref.watch(serverChoiceSupportedProvider)) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Flexible(
                child: Text(l10n.serverCurrent(serverLabel(server)), style: textTheme.bodyMedium?.copyWith(color: AppColors.muted), overflow: TextOverflow.ellipsis),
              ),
              TextButton(key: const Key('login-server'), onPressed: _busy ? null : () => context.go('/server'), child: Text(l10n.serverChange)),
            ],
          ),
        ],
        const SizedBox(height: 16),
        const LanguageToggle(),
      ],
    );
  }
}
