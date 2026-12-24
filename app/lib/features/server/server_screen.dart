import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/offline/connectivity.dart';
import '../../core/server/server_address.dart';
import '../../core/server/server_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/language.dart';
import '../auth/application/auth_controller.dart';
import '../auth/presentation/login_layout.dart';
import 'pending_changes_dialog.dart';
import 'server_switch.dart';

/// Scelta del server nell'app Android: al primo avvio, e per cambiarlo dall'accesso o dall'account.
class ServerScreen extends StatelessWidget {
  const ServerScreen({super.key});

  @override
  Widget build(BuildContext context) => const LoginLayout(child: ServerForm());
}

class ServerForm extends ConsumerStatefulWidget {
  const ServerForm({super.key});

  @override
  ConsumerState<ServerForm> createState() => _ServerFormState();
}

class _ServerFormState extends ConsumerState<ServerForm> {
  /// Server in uso quando si apre la schermata (null: primo avvio).
  late final _current = ref.read(serverProvider);
  late final _address = TextEditingController(text: _current == null ? '' : serverLabel(_current));
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  static String _message(ServerProblem problem) => switch (problem) {
    ServerProblem.invalid => l10n.serverErrorInvalid,
    ServerProblem.insecure => l10n.serverErrorInsecure,
    ServerProblem.unreachable => l10n.serverErrorUnreachable,
    ServerProblem.certificate => l10n.serverErrorCertificate,
    ServerProblem.notTravelPlanner => l10n.serverErrorOther,
  };

  void _back() => context.go(ref.read(authControllerProvider) is Authenticated ? '/account' : '/login');

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_current case final current?) {
        await _change(current);
      } else {
        await ref.read(serverProvider.notifier).connect(_address.text);
        if (mounted) _back();
      }
    } on ServerException catch (e) {
      if (mounted) setState(() => _error = _message(e.problem));
    } catch (e) {
      debugPrint('Server non impostato: $e');
      if (mounted) setState(() => _error = _current == null ? l10n.serverErrorSave : l10n.serverRestart);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _change(String current) async {
    // Senza schema si intende quello del server in uso, se è lo stesso (in sviluppo può essere http).
    final typed = _address.text.trim();
    if (typed == serverLabel(current)) return _back();
    final address = await ref.read(serverCheckerProvider)(parseServerAddress(typed));
    if (!mounted) return;
    if (address == current) return _back();
    if (!await confirmLosingPending(context, ref, title: l10n.serverPendingTitle, message: l10n.serverPending, action: l10n.serverChangeAnyway, ofAnyone: true)) return;
    if (ref.read(authControllerProvider) is Authenticated && !await ref.read(serverProbeProvider)()) {
      if (!mounted) return;
      final confirmed = await confirmLoss(
        context,
        title: l10n.serverOldUnreachableTitle,
        message: l10n.serverOldUnreachable(serverLabel(current)),
        action: l10n.serverChangeAnyway,
      );
      if (!confirmed) return;
    }
    await ref.read(serverSwitchProvider)(address);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final changing = _current != null;
    return PopScope(
      canPop: !changing,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !_busy) _back();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(changing ? l10n.serverChangeTitle : l10n.serverTitle, style: textTheme.headlineMedium),
          const SizedBox(height: 12),
          Text(changing ? l10n.serverChangeHint : l10n.serverHint, style: textTheme.bodyLarge?.copyWith(color: AppColors.muted)),
          const SizedBox(height: 32),
          TextField(
            key: const Key('server-address'),
            controller: _address,
            enabled: !_busy,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(labelText: l10n.serverLabel, hintText: 'viaggi.example.com'),
            onSubmitted: (_) => _submit(),
          ),
          if (_error case final error?) ...[
            const SizedBox(height: 16),
            VisibleError(error, key: const Key('server-error')),
          ],
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const Key('server-submit'),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Text(changing ? l10n.serverChangeTitle : l10n.serverContinue),
            ),
          ),
          const SizedBox(height: 16),
          if (changing)
            SizedBox(
              width: double.infinity,
              child: TextButton(onPressed: _busy ? null : _back, child: Text(l10n.commonCancel)),
            )
          else
            const LanguageToggle(),
        ],
      ),
    );
  }
}
