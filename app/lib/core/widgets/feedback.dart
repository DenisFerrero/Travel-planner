import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../theme/app_theme.dart';

void showMessage(BuildContext context, String message, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    // Con un'azione resterebbe finché non la si chiude: basta un po' più di tempo per toccarla.
    ..showSnackBar(SnackBar(content: Text(message), action: action, persist: false, duration: Duration(seconds: action == null ? 4 : 8)));
}

/// Errore in fondo a un modulo che scorre: quando compare (o cambia) si porta in vista, perché sul telefono il
/// pulsante che lo provoca sta sotto e il messaggio resterebbe nascosto.
class VisibleError extends StatefulWidget {
  const VisibleError(this.message, {super.key});

  final String message;

  @override
  State<VisibleError> createState() => _VisibleErrorState();
}

class _VisibleErrorState extends State<VisibleError> {
  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void didUpdateWidget(VisibleError oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message != widget.message) _show();
  }

  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Scrollable.ensureVisible(context, alignment: 1, duration: const Duration(milliseconds: 200));
      });

  @override
  Widget build(BuildContext context) => Text(widget.message, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.error));
}

/// Errore di caricamento con possibilità di riprovare.
class LoadError extends StatelessWidget {
  const LoadError({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.error)),
          const SizedBox(height: 12),
          TextButton(onPressed: onRetry, child: Text(l10n.commonRetry)),
        ],
      ),
    );
  }
}

/// Riquadro per gli stati vuoti: dice cosa manca e come rimediare.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action});

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Align(
      alignment: Alignment.topLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 560),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.contour),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: AppColors.water, size: 28),
            const SizedBox(height: 12),
            Text(title, style: textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(message, style: textTheme.bodyLarge?.copyWith(color: AppColors.muted)),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

/// Riga di informazione con icona, usata nei riepiloghi (date, giornate, tappe).
class InfoChip extends StatelessWidget {
  const InfoChip({super.key, required this.icon, required this.label, this.color, this.wrap = false});

  final IconData icon;
  final String label;

  /// Nullo = testo attenuato del tema.
  final Color? color;

  /// Se vero il testo va a capo invece di essere troncato (avvisi da leggere per intero).
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? AppColors.muted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: wrap ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Padding(padding: EdgeInsets.only(top: wrap ? 3 : 0), child: Icon(icon, size: 16, color: color)),
        const SizedBox(width: 6),
        Flexible(child: Text(label, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: color), overflow: wrap ? null : TextOverflow.ellipsis)),
      ],
    );
  }
}

/// Dialog a tutto schermo su mobile, finestra centrata su schermi larghi.
Future<T?> showAdaptiveSheet<T>(BuildContext context, {required WidgetBuilder builder, double maxWidth = 560}) {
  final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
  if (compact) {
    return Navigator.of(context, rootNavigator: true).push<T>(MaterialPageRoute(fullscreenDialog: true, builder: builder));
  }
  return showDialog<T>(
    context: context,
    builder: (context) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: 680), child: builder(context)),
    ),
  );
}
