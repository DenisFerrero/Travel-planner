import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../application/auth_controller.dart';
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

enum _Step { email, code }

class LoginForm extends ConsumerStatefulWidget {
  const LoginForm({super.key});

  @override
  ConsumerState<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends ConsumerState<LoginForm> {
  static const _resendSeconds = 60;
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  /// Link allineati al bordo del modulo, con area di tocco comunque di 48 px in altezza.
  static final _inlineLink = TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 48));

  final _emailController = TextEditingController();
  final _codeController = TextEditingController();
  var _step = _Step.email;
  var _busy = false;
  String? _error;
  var _resendIn = 0;
  Timer? _resendTimer;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  String get _email => _emailController.text.trim().toLowerCase();

  Future<void> _sendCode() async {
    if (!_emailPattern.hasMatch(_email)) {
      setState(() => _error = 'Inserisci un indirizzo email valido, ad esempio nome@esempio.it.');
      return;
    }
    await _run(() async {
      await ref.read(authControllerProvider.notifier).requestOtp(_email);
      _codeController.clear();
      _step = _Step.code;
      _startResendCountdown();
    });
  }

  Future<void> _verify() async {
    final code = _codeController.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'Il codice è composto da 6 cifre.');
      return;
    }
    await _run(() => ref.read(authControllerProvider.notifier).verifyOtp(_email, code));
  }

  Future<void> _resend() async {
    await _run(() async {
      await ref.read(authControllerProvider.notifier).requestOtp(_email);
      _codeController.clear();
      _startResendCountdown();
    });
  }

  void _useAnotherEmail() {
    _resendTimer?.cancel();
    setState(() {
      _step = _Step.email;
      _error = null;
      _resendIn = 0;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startResendCountdown() {
    _resendTimer?.cancel();
    _resendIn = _resendSeconds;
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      setState(() => _resendIn--);
      if (_resendIn <= 0) timer.cancel();
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isEmailStep = _step == _Step.email;

    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(isEmailStep ? 'Accedi' : 'Controlla la posta', style: textTheme.headlineMedium),
          const SizedBox(height: 12),
          Text(
            isEmailStep
                ? "Inserisci l'email del tuo account: ti invieremo un codice di accesso."
                : 'Se $_email è registrata, riceverai un codice di 6 cifre. Il codice scade tra 10 minuti.',
            style: textTheme.bodyLarge?.copyWith(color: AppColors.muted),
          ),
          const SizedBox(height: 32),
          if (isEmailStep)
            TextField(
              key: const Key('email-field'),
              controller: _emailController,
              enabled: !_busy,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _sendCode(),
              decoration: InputDecoration(labelText: 'Email', errorText: _error, errorMaxLines: 3),
            )
          else
            TextField(
              key: const Key('code-field'),
              controller: _codeController,
              enabled: !_busy,
              autofocus: true,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
              textInputAction: TextInputAction.done,
              onChanged: (value) {
                if (value.length == 6) _verify();
              },
              onSubmitted: (_) => _verify(),
              style: textTheme.headlineSmall?.copyWith(letterSpacing: 10),
              decoration: InputDecoration(labelText: 'Codice', errorText: _error, errorMaxLines: 3),
            ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _busy ? null : (isEmailStep ? _sendCode : _verify),
              child: _busy
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Text(isEmailStep ? 'Invia codice' : 'Accedi'),
            ),
          ),
          const SizedBox(height: 16),
          if (isEmailStep)
            Text(
              "Gli account sono creati dall'amministratore. Se non ne hai uno, chiedi un invito.",
              style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
            )
          else
            Wrap(
              spacing: 28,
              runSpacing: 4,
              children: [
                TextButton(
                  style: _inlineLink,
                  onPressed: _busy || _resendIn > 0 ? null : _resend,
                  child: Text(_resendIn > 0 ? 'Nuovo codice tra $_resendIn s' : 'Invia un nuovo codice'),
                ),
                TextButton(
                  style: _inlineLink,
                  onPressed: _busy ? null : _useAnotherEmail,
                  child: const Text("Usa un'altra email"),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
