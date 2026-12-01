import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';

/// Pannello "mappa": curve di livello attraversate da un percorso tratteggiato con le tappe.
class ContourPanel extends StatelessWidget {
  const ContourPanel({super.key, required this.compact});

  /// Versione ridotta per la fascia superiore su mobile.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final padding = compact ? 24.0 : 56.0;
    // Il riquadro del marchio è lo stesso nei due temi: inchiostro della mappa stampata.
    return ColoredBox(
      color: AppPalette.light.ink,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRect(child: CustomPaint(painter: _ContourPainter(compact: compact))),
          Padding(
            padding: EdgeInsets.all(padding),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Travel Planner',
                  style: (compact ? textTheme.headlineMedium : textTheme.displaySmall)
                      ?.copyWith(color: Colors.white),
                ),
                SizedBox(height: compact ? 4 : 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Text(
                    l10n.loginTagline,
                    style: (compact ? textTheme.bodyMedium : textTheme.titleLarge)
                        ?.copyWith(color: AppPalette.light.contour, fontWeight: FontWeight.w400),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ContourPainter extends CustomPainter {
  _ContourPainter({required this.compact});

  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = const Color(0xFF2C5A63);
    final shortSide = size.shortestSide;

    // Due rilievi, uno in alto a sinistra e uno in basso a destra.
    _drawHill(canvas, Offset(size.width * 0.22, size.height * 0.28), shortSide * 0.07, shortSide * 0.055, 9, 0.3, linePaint);
    _drawHill(canvas, Offset(size.width * 0.86, size.height * 0.78), shortSide * 0.05, shortSide * 0.06, 8, 1.7, linePaint);

    // Su mobile il titolo occupa la parte bassa della fascia: il percorso resta nella metà superiore.
    final stops = compact
        ? [Offset(size.width * 0.6, size.height * 0.42), Offset(size.width * 0.76, size.height * 0.27), Offset(size.width * 0.91, size.height * 0.13)]
        : [Offset(size.width * 0.38, size.height * 0.56), Offset(size.width * 0.62, size.height * 0.36), Offset(size.width * 0.84, size.height * 0.16)];
    final start = compact ? Offset(size.width * 0.42, size.height * 0.56) : Offset(size.width * 0.18, size.height * 0.68);

    final route = Path()..moveTo(start.dx, start.dy);
    var previous = start;
    for (final stop in stops) {
      final control = Offset((previous.dx + stop.dx) / 2 + (stop.dy - previous.dy) * 0.35, (previous.dy + stop.dy) / 2);
      route.quadraticBezierTo(control.dx, control.dy, stop.dx, stop.dy);
      previous = stop;
    }

    final routePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = compact ? 2.5 : 3
      ..strokeCap = StrokeCap.round
      ..color = AppColors.trail;
    for (final PathMetric metric in route.computeMetrics()) {
      const dash = 10.0, gap = 8.0;
      for (var distance = 0.0; distance < metric.length; distance += dash + gap) {
        canvas.drawPath(metric.extractPath(distance, math.min(distance + dash, metric.length)), routePaint);
      }
    }

    final fill = Paint()..color = AppColors.trail;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = AppPalette.light.ink;
    for (var i = 0; i < stops.length; i++) {
      final radius = (i == stops.length - 1 ? 10.0 : 7.0) * (compact ? 0.85 : 1);
      canvas.drawCircle(stops[i], radius, fill);
      canvas.drawCircle(stops[i], radius, ring);
    }
  }

  void _drawHill(Canvas canvas, Offset center, double base, double gap, int levels, double phase, Paint paint) {
    for (var level = 0; level < levels; level++) {
      final radius = base + level * gap;
      final path = Path();
      const steps = 120;
      for (var i = 0; i <= steps; i++) {
        final theta = i / steps * 2 * math.pi;
        final wobble = 1 + 0.13 * math.sin(3 * theta + phase + level * 0.35) + 0.06 * math.sin(5 * theta + 1.3 + level * 0.2);
        final point = center + Offset(math.cos(theta), math.sin(theta) * 0.8) * radius * wobble;
        i == 0 ? path.moveTo(point.dx, point.dy) : path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path..close(), paint);
    }
  }

  @override
  bool shouldRepaint(_ContourPainter oldDelegate) => oldDelegate.compact != compact;
}
