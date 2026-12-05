import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/dates.dart';
import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';
import '../data/weather_models.dart';

/// Quanti giorni prima o dopo si cercano giornate senza pioggia.
const _nearDays = 3;

/// Giornate del viaggio entro [_nearDays] giorni con una previsione senza pioggia probabile, dalla più vicina.
List<(TripDay, DayWeather)> dryDaysNear(Trip trip, TripDay day, TripWeather forecast) {
  final result = <(TripDay, DayWeather)>[];
  for (final other in trip.days) {
    if (other.id == day.id || daysBetween(day.date, other.date).abs() > _nearDays) continue;
    final weather = forecast.forDay(other.id);
    if (weather != null && !weather.likelyRain && (weather.rain?.isEmpty ?? true)) result.add((other, weather));
  }
  result.sort((a, b) => daysBetween(day.date, a.$1.date).abs().compareTo(daysBetween(day.date, b.$1.date).abs()));
  return result;
}

/// Pioggia sulle tappe all'aperto di [day] e giornate vicine senza pioggia con cui scambiarla.
Future<void> showRainSheet(BuildContext context, {required String tripId, required String dayId}) =>
    showAdaptiveSheet<void>(context, builder: (_) => _RainSheet(tripId: tripId, dayId: dayId));

/// Sceglie la giornata con cui scambiare il programma di [day] e lo scambia.
Future<void> showSwapDayDialog(BuildContext context, Trip trip, TripDay day) async {
  final forecast = ProviderScope.containerOf(context).read(tripWeatherProvider(trip.id)).value;
  final other = await showDialog<TripDay>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(l10n.daySwapChoose),
      children: [
        for (final (i, d) in trip.days.indexed)
          if (d.id != day.id)
            SimpleDialogOption(
              key: Key('swap-with-${d.id}'),
              onPressed: () => Navigator.of(context).pop(d),
              child: _DayLine(index: i, day: d, weather: forecast?.forDay(d.id)),
            ),
      ],
    ),
  );
  if (other != null && context.mounted) await swapDays(context, trip, day, other);
}

/// Chiede conferma e scambia il programma delle due giornate; vero se fatto.
Future<bool> swapDays(BuildContext context, Trip trip, TripDay day, TripDay other) async {
  final fixed = [...day.stops, ...other.stops].where((s) => s.fixedTime != null).length;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.daySwapTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.daySwapBody(Fmt.longDate(day.date), Fmt.longDate(other.date))),
          if (fixed > 0) ...[
            const SizedBox(height: 12),
            InfoChip(icon: Icons.push_pin_outlined, label: l10n.daySwapFixedTimes(fixed), color: AppColors.attention, wrap: true),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
        FilledButton(key: const Key('swap-confirm'), onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.daySwapConfirm)),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  final error = await ProviderScope.containerOf(context)
      .read(tripControllerProvider(trip.id).notifier)
      .mutate((r) => r.swapDays(trip.id, day.id, other.id));
  if (!context.mounted) return error == null;
  showMessage(context, error ?? l10n.daySwapDone);
  return error == null;
}

class _RainSheet extends ConsumerWidget {
  const _RainSheet({required this.tripId, required this.dayId});

  final String tripId;
  final String dayId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(tripControllerProvider(tripId)).value;
    final forecast = ref.watch(tripWeatherProvider(tripId)).value;
    final day = trip?.days.where((d) => d.id == dayId).firstOrNull;
    final weather = day == null ? null : forecast?.forDay(day.id);
    final textTheme = Theme.of(context).textTheme;
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;

    final Widget content;
    if (trip == null || day == null || forecast == null || weather == null) {
      content = const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));
    } else {
      final rainy = weather.rainyStops(day);
      final dry = dryDaysNear(trip, day, forecast);
      content = ListView(
        padding: EdgeInsets.fromLTRB(compact ? 16 : 24, compact ? 8 : 0, compact ? 16 : 24, 24),
        shrinkWrap: !compact,
        children: [
          Text(l10n.dayHeading(trip.days.indexOf(day) + 1, Fmt.longDate(day.date)), style: textTheme.labelLarge?.copyWith(color: AppColors.water)),
          const SizedBox(height: 6),
          InfoChip(icon: weather.kind.icon, label: weather.summary, color: AppColors.water),
          const SizedBox(height: 20),
          Text(l10n.rainSheetStops, style: textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final stop in rainy)
            ListTile(
              key: Key('rain-stop-${stop.id}'),
              contentPadding: EdgeInsets.zero,
              leading: Icon(stop.category.icon, color: AppColors.muted),
              title: Text(stop.name),
              // Il "·" di Overpass si attacca alla parola che segue: orari e pioggia su due righe.
              subtitle: Text(switch (weather.rainFor(stop.id)) {
                final rain? => '${Fmt.clock(stop.arrivalMinute)}–${Fmt.clock(stop.departureMinute)}\n${l10n.stopRain(rain.probability, Fmt.clock(rain.fromMinute))}',
                null => '${Fmt.clock(stop.arrivalMinute)}–${Fmt.clock(stop.departureMinute)}',
              }),
            ),
          const SizedBox(height: 16),
          Text(l10n.rainSheetDryDays, style: textTheme.titleMedium),
          const SizedBox(height: 8),
          if (dry.isEmpty)
            Text(l10n.rainSheetNoDryDays, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted))
          else
            for (final (other, otherWeather) in dry)
              ListTile(
                key: Key('dry-day-${other.id}'),
                contentPadding: EdgeInsets.zero,
                title: _DayLine(index: trip.days.indexOf(other), day: other, weather: otherWeather),
                trailing: trip.role.canEdit
                    ? OutlinedButton.icon(
                        key: Key('swap-${other.id}'),
                        onPressed: () async {
                          if (await swapDays(context, trip, day, other) && context.mounted) Navigator.of(context).pop();
                        },
                        icon: const Icon(Icons.swap_horiz, size: 18),
                        label: Text(l10n.daySwapConfirm),
                      )
                    : null,
              ),
          const SizedBox(height: 16),
          Text(l10n.rainSheetSource(forecast.source), style: textTheme.labelSmall?.copyWith(color: AppColors.muted)),
        ],
      );
    }

    final title = Text(l10n.rainSheetTitle);
    if (compact) {
      return Scaffold(
        appBar: AppBar(title: title, leading: IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close))),
        body: content,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 12, 4),
          child: Row(
            children: [
              Expanded(child: DefaultTextStyle(style: textTheme.titleLarge!, child: title)),
              IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
            ],
          ),
        ),
        Flexible(child: content),
      ],
    );
  }
}

/// "Giorno 3 · mar 12 apr · Vigne" con la previsione sotto, se c'è.
class _DayLine extends StatelessWidget {
  const _DayLine({required this.index, required this.day, this.weather});

  final int index;
  final TripDay day;
  final DayWeather? weather;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final weather = this.weather;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l10n.dayHeading(index + 1, Fmt.shortDate(day.date)), style: textTheme.bodyLarge),
        Text(day.title ?? (day.stops.isEmpty ? l10n.daySwapEmpty : l10n.tripsStops(day.stops.length)),
            style: textTheme.bodyMedium?.copyWith(color: AppColors.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
        if (weather != null) ...[
          const SizedBox(height: 2),
          InfoChip(icon: weather.kind.icon, label: weather.summary, color: AppColors.water, wrap: true),
        ],
      ],
    );
  }
}
