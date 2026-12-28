import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_exception.dart';
import '../../core/countries.dart';
import '../../core/dates.dart';
import '../../core/formatting.dart';
import '../../core/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/feedback.dart';
import '../trips/data/trip_models.dart';
import 'home_place.dart';

/// Tipo di documento per viaggiare, allineato a TravelDocumentKind dell'API.
enum TravelDocumentKind {
  idCard('IdCard', Icons.badge_outlined),
  passport('Passport', Icons.menu_book_outlined),
  visa('Visa', Icons.approval_outlined),
  travelAuthorization('TravelAuthorization', Icons.verified_outlined),
  drivingLicence('DrivingLicence', Icons.directions_car_outlined);

  const TravelDocumentKind(this.apiName, this.icon);

  final String apiName;
  final IconData icon;

  String get label => switch (this) {
        idCard => l10n.docKindIdCard,
        passport => l10n.docKindPassport,
        visa => l10n.docKindVisa,
        travelAuthorization => l10n.docKindTravelAuthorization,
        drivingLicence => l10n.docKindDrivingLicence,
      };

  static TravelDocumentKind fromApi(String? value) => values.firstWhere((k) => k.apiName == value, orElse: () => idCard);
}

/// Documento per viaggiare: tipo, paese che lo rilascia, scadenza. Mai numeri.
class TravelDocument {
  const TravelDocument({required this.kind, required this.country, required this.expiresOn});

  final TravelDocumentKind kind;
  final String country;
  final DateTime expiresOn;

  factory TravelDocument.fromJson(Map<String, dynamic> json) => TravelDocument(
        // Il server scrive il tipo come numero (ordine dell'enum) o come nome.
        kind: json['kind'] is int ? TravelDocumentKind.values[json['kind'] as int] : TravelDocumentKind.fromApi(json['kind'] as String?),
        country: json['country'] as String,
        expiresOn: parseDate(json['expiresOn'] as String),
      );

  Map<String, dynamic> toJson() => {'kind': kind.apiName, 'country': country, 'expiresOn': isoDate(expiresOn)};
}

/// Documenti salvati (vuoto se non ci sono o non si riesce a leggerli, es. offline).
final travelDocumentsProvider = FutureProvider<List<TravelDocument>>((ref) async {
  try {
    return await ref.watch(homeRepositoryProvider).loadDocuments();
  } on ApiException {
    return const [];
  }
});

/// Paesi in cui a chi ha la carta d'identità di uno di loro basta quella: Unione europea, SEE, Svizzera, microstati e
/// i paesi dei Balcani e del Caucaso che la accettano. Altrove serve il passaporto.
const idCardCountries = {
  'AT', 'BE', 'BG', 'HR', 'CY', 'CZ', 'DK', 'EE', 'FI', 'FR', 'DE', 'GR', 'HU', 'IE', 'IT', 'LV', 'LT', 'LU', 'MT', 'NL', 'PL', 'PT', 'RO', 'SK',
  'SI', 'ES', 'SE', 'IS', 'LI', 'NO', 'CH', 'MC', 'SM', 'VA', 'AD', 'AL', 'BA', 'ME', 'MK', 'RS', 'GE', 'MD', 'AX', 'GI', 'GP', 'MQ', 'GF', 'RE', 'YT', 'MF',
};

/// Avvisi sui documenti per un viaggio: dove serve il passaporto (e non ce n'è uno valido fino alla fine), e i documenti
/// che scadono prima della fine del viaggio (la patente solo se ci sono tratte in auto, visti e autorizzazioni solo
/// per i paesi del viaggio).
List<String> documentWarnings(Trip trip, List<TravelDocument> documents) {
  final warnings = <String>[];
  bool validUntilEnd(TravelDocument d) => !d.expiresOn.isBefore(trip.endDate);
  final passportCountries = [for (final c in trip.countries) if (!idCardCountries.contains(c.code)) c];
  final passport = documents.where((d) => d.kind == TravelDocumentKind.passport);
  if (passportCountries.isNotEmpty && !passport.any(validUntilEnd)) {
    final first = passportCountries.first;
    warnings.add(l10n.docNeedsPassport('${first.place} (${countryName(first.code)})'));
  }
  final codes = {for (final c in trip.countries) c.code};
  final driving = trip.journeys.any((j) => j.legs.any((l) => l.kind == JourneyLegKind.car || l.kind.isRental));
  for (final d in documents) {
    final relevant = switch (d.kind) {
      TravelDocumentKind.idCard || TravelDocumentKind.passport => true,
      TravelDocumentKind.drivingLicence => driving,
      TravelDocumentKind.visa || TravelDocumentKind.travelAuthorization => codes.contains(d.country),
    };
    if (relevant && !validUntilEnd(d)) {
      warnings.add(d.expiresOn.isBefore(trip.startDate)
          ? l10n.docExpired(d.kind.label, countryName(d.country), Fmt.shortDate(d.expiresOn))
          : l10n.docExpiresDuring(d.kind.label, countryName(d.country), Fmt.shortDate(d.expiresOn)));
    }
  }
  return warnings;
}

/// Avvisi sui documenti di chi usa l'app per questo viaggio (nessun riquadro se non ce ne sono).
class DocumentWarnings extends ConsumerWidget {
  const DocumentWarnings({super.key, required this.trip, this.margin = const EdgeInsets.only(bottom: 12)});

  final Trip trip;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final warnings = documentWarnings(trip, ref.watch(travelDocumentsProvider).value ?? const []);
    if (warnings.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const Key('document-warnings'),
      padding: const EdgeInsets.all(12),
      margin: margin,
      decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.attention)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final w in warnings)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: InfoChip(icon: Icons.badge_outlined, label: w, color: AppColors.attention, wrap: true),
            ),
        ],
      ),
    );
  }
}

/// Riga dell'account: i documenti per viaggiare, da aggiungere, cambiare e togliere.
class TravelDocumentsSection extends ConsumerWidget {
  const TravelDocumentsSection({super.key, this.labelWidth = accountLabelWidth + accountLabelGap});

  final double labelWidth;

  Future<void> _save(BuildContext context, WidgetRef ref, List<TravelDocument> documents) async {
    try {
      await ref.read(homeRepositoryProvider).saveDocuments(documents);
      ref.invalidate(travelDocumentsProvider);
    } on ApiException catch (e) {
      if (context.mounted) showMessage(context, e.message);
    }
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, List<TravelDocument> documents, [int? index]) async {
    final result = await showDialog<TravelDocument>(context: context, builder: (_) => _DocumentDialog(document: index == null ? null : documents[index]));
    if (result == null || !context.mounted) return;
    await _save(context, ref, [for (final (i, d) in documents.indexed) i == index ? result : d, if (index == null) result]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final documents = ref.watch(travelDocumentsProvider).value ?? const <TravelDocument>[];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: labelWidth, child: Text(l10n.docsLabel, style: textTheme.bodyLarge?.copyWith(color: AppColors.muted))),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (documents.isEmpty) Text(l10n.docsNone, style: textTheme.bodyLarge?.copyWith(color: AppColors.muted)),
                for (final (i, d) in documents.indexed)
                  InkWell(
                    key: ValueKey('travel-document-$i'),
                    onTap: () => _edit(context, ref, documents, i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Icon(d.kind.icon, size: 20, color: AppColors.water),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text('${d.kind.label} · ${countryName(d.country)}', style: textTheme.bodyLarge),
                          ),
                          Text(l10n.docExpiresOn(Fmt.shortDate(d.expiresOn)), style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                          IconButton(
                            tooltip: l10n.commonDelete,
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _save(context, ref, [for (final (j, x) in documents.indexed) if (j != i) x]),
                            icon: const Icon(Icons.close, size: 18),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 4),
                Text(l10n.docsHint, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('travel-document-add'),
                  onPressed: () => _edit(context, ref, documents),
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(l10n.docsAdd),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DocumentDialog extends StatefulWidget {
  const _DocumentDialog({this.document});

  final TravelDocument? document;

  @override
  State<_DocumentDialog> createState() => _DocumentDialogState();
}

class _DocumentDialogState extends State<_DocumentDialog> {
  late var _kind = widget.document?.kind ?? TravelDocumentKind.idCard;
  late var _country = widget.document?.country ?? (currentLanguage == 'es' ? 'ES' : currentLanguage == 'en' ? 'GB' : 'IT');
  late DateTime? _expires = widget.document?.expiresOn;

  @override
  Widget build(BuildContext context) {
    final codes = [...countryCodes]..sort((a, b) => countryName(a).compareTo(countryName(b)));
    return AlertDialog(
      title: Text(widget.document == null ? l10n.docsAdd : l10n.docsEdit),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<TravelDocumentKind>(
              key: const Key('travel-document-kind'),
              initialValue: _kind,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.docsKind),
              items: [for (final k in TravelDocumentKind.values) DropdownMenuItem(value: k, child: Text(k.label))],
              onChanged: (k) => setState(() => _kind = k!),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const Key('travel-document-country'),
              initialValue: _country,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.docsCountry),
              items: [for (final c in codes) DropdownMenuItem(value: c, child: Text(countryName(c), overflow: TextOverflow.ellipsis))],
              onChanged: (c) => setState(() => _country = c!),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('travel-document-expires'),
              onPressed: () async {
                final now = DateTime.now();
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _expires ?? DateTime(now.year + 1, now.month, now.day),
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100, 12, 31),
                  helpText: l10n.docsExpires,
                );
                if (picked != null) setState(() => _expires = picked);
              },
              icon: const Icon(Icons.event_outlined),
              label: Text(_expires == null ? l10n.docsExpires : l10n.docExpiresOn(Fmt.shortDate(_expires!))),
            ),
            const SizedBox(height: 8),
            Text(l10n.docsNoNumbers, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.muted)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(
          key: const Key('travel-document-save'),
          onPressed: _expires == null ? null : () => Navigator.of(context).pop(TravelDocument(kind: _kind, country: _country, expiresOn: _expires!)),
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}
