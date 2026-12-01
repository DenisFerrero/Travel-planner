import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/language.dart';
import '../application/auth_controller.dart';
import '../data/auth_models.dart';
import 'contour_panel.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  static const splitBreakpoint = 900.0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(builder: (context, constraints) {
        if (constraints.maxWidth >= splitBreakpoint) {
          return Row(
            children: [
              const Expanded(flex: 11, child: ContourPanel(compact: false)),
              Expanded(
                flex: 9,
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 64, vertical: 48),
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 400), child: const LoginForm()),
                  ),
                ),
              ),
            ],
          );
        }

        final bandHeight = (constraints.maxHeight * 0.3).clamp(190.0, 260.0);
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: bandHeight, child: const ContourPanel(compact: true)),
              const Padding(padding: EdgeInsets.fromLTRB(24, 32, 24, 32), child: LoginForm()),
            ],
          ),
        );
      }),
    );
  }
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
        const SizedBox(height: 16),
        const LanguageToggle(),
      ],
    );
  }
}
