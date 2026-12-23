import 'package:material_ui/material_ui.dart';

import 'contour_panel.dart';

/// Schermate prima dell'accesso (accesso, scelta del server): il pannello con la mappa di fianco al modulo, o sopra
/// sul telefono.
class LoginLayout extends StatelessWidget {
  const LoginLayout({super.key, required this.child});

  final Widget child;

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
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 400), child: child),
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
              Padding(padding: const EdgeInsets.fromLTRB(24, 32, 24, 32), child: child),
            ],
          ),
        );
      }),
    );
  }
}
