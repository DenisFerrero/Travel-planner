import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../application/trip_controller.dart';
import '../data/checklist_templates.dart';
import '../data/trip_models.dart';

/// "3 cose da fare, 8 voci nei bagagli" (nel font dell'app il "·" si attacca alla parola che segue).
String templateCounts(ChecklistTemplate template) => [
      if (template.countOf(ChecklistKind.todo) case final n when n > 0) l10n.templatesTodoCount(n),
      if (template.countOf(ChecklistKind.packing) case final n when n > 0) l10n.templatesPackingCount(n),
    ].join(', ');

/// Menu delle liste modello nelle liste del viaggio: usarne una, salvare queste, gestirle.
class ChecklistTemplatesMenu extends StatelessWidget {
  const ChecklistTemplatesMenu({super.key, required this.trip, this.showLabel = false});

  final Trip trip;

  /// Sugli schermi larghi il pulsante ha anche il testo.
  final bool showLabel;

  @override
  Widget build(BuildContext context) => MenuAnchor(
        builder: (context, controller, _) {
          void toggle() => controller.isOpen ? controller.close() : controller.open();
          return showLabel
              ? OutlinedButton.icon(
                  key: const Key('templates-menu'),
                  style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                  onPressed: toggle,
                  icon: const Icon(Icons.bookmarks_outlined, size: 18),
                  label: Text(l10n.templatesTitle),
                )
              : IconButton(key: const Key('templates-menu'), tooltip: l10n.templatesTitle, onPressed: toggle, icon: const Icon(Icons.bookmarks_outlined));
        },
        menuChildren: [
          if (trip.role.canEdit)
            MenuItemButton(
              leadingIcon: const Icon(Icons.playlist_add),
              onPressed: () => showUseTemplateSheet(context, trip),
              child: Text(l10n.templatesUse),
            ),
          if (trip.checklist.isNotEmpty)
            MenuItemButton(
              leadingIcon: const Icon(Icons.bookmark_add_outlined),
              onPressed: () => showSaveTemplateDialog(context, trip),
              child: Text(l10n.templatesSaveAs),
            ),
          MenuItemButton(
            leadingIcon: const Icon(Icons.edit_note),
            onPressed: () => showTemplatesSheet(context),
            child: Text(l10n.templatesManageButton),
          ),
        ],
      );
}

/// Contenuto che dipende dalle liste modello: attesa, errore (anche offline senza copia sul dispositivo) o elenco.
class _TemplatesLoader extends ConsumerWidget {
  const _TemplatesLoader({required this.builder});

  final Widget Function(List<ChecklistTemplate> templates) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (ref.watch(checklistTemplatesProvider)) {
        AsyncData(:final value) => builder(value),
        AsyncError(:final error) => Padding(
            padding: const EdgeInsets.all(24),
            child: Text(error is ApiException ? error.message : l10n.templatesLoadFailed,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
          ),
        _ => const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
      };
}

/// Scelta di una lista modello da aggiungere al viaggio: un tocco e le voci che mancano entrano nelle liste.
Future<void> showUseTemplateSheet(BuildContext context, Trip trip) =>
    showAdaptiveSheet<void>(context, builder: (_) => _UseTemplateSheet(trip: trip));

class _UseTemplateSheet extends ConsumerStatefulWidget {
  const _UseTemplateSheet({required this.trip});

  final Trip trip;

  @override
  ConsumerState<_UseTemplateSheet> createState() => _UseTemplateSheetState();
}

class _UseTemplateSheetState extends ConsumerState<_UseTemplateSheet> {
  var _busy = false;

  /// Il viaggio come è adesso: le liste possono essere cambiate da quando si è aperta la scelta.
  Trip get _trip => ref.read(tripControllerProvider(widget.trip.id)).value ?? widget.trip;

  Future<void> _use(ChecklistTemplate template) async {
    final drafts = template.missingIn(_trip);
    if (drafts.isEmpty) {
      showMessage(context, l10n.templatesNothingToAdd(template.name));
      return;
    }
    setState(() => _busy = true);
    final error = await ref.read(tripControllerProvider(widget.trip.id).notifier).mutate((r) => r.createChecklistItems(widget.trip.id, drafts));
    if (!mounted) return;
    if (error != null) {
      setState(() => _busy = false);
      showMessage(context, error);
      return;
    }
    Navigator.of(context).pop();
    showMessage(context, l10n.templatesApplied(drafts.length, template.name));
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final trip = ref.watch(tripControllerProvider(widget.trip.id)).value ?? widget.trip;
    return Scaffold(
      backgroundColor: Theme.of(context).dialogTheme.backgroundColor ?? AppColors.surface,
      appBar: AppBar(
        title: Text(l10n.templatesUse),
        automaticallyImplyLeading: false,
        leading: IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
      ),
      body: _TemplatesLoader(
        builder: (templates) => ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Text(templates.isEmpty ? l10n.templatesEmpty : l10n.templatesUseHint, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
            ),
            for (final template in templates)
              Builder(builder: (context) {
                final missing = template.missingIn(trip).length;
                final counts = templateCounts(template);
                return ListTile(
                  key: Key('use-template-${template.id}'),
                  enabled: !_busy,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: Icon(Icons.bookmark_outline, color: AppColors.water),
                  title: Text(template.name),
                  subtitle: Text(missing == 0 ? '$counts, ${l10n.templatesAllPresent}' : counts),
                  trailing: Icon(Icons.playlist_add, color: missing == 0 ? AppColors.muted : null),
                  onTap: () => _use(template),
                );
              }),
            if (templates.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => showTemplateEditor(context),
                    icon: const Icon(Icons.add),
                    label: Text(l10n.templatesNew),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Salva le liste del viaggio come lista modello (o ne sostituisce una con lo stesso nome).
Future<void> showSaveTemplateDialog(BuildContext context, Trip trip) =>
    showDialog<void>(context: context, builder: (_) => _SaveTemplateDialog(trip: trip));

class _SaveTemplateDialog extends ConsumerStatefulWidget {
  const _SaveTemplateDialog({required this.trip});

  final Trip trip;

  @override
  ConsumerState<_SaveTemplateDialog> createState() => _SaveTemplateDialogState();
}

class _SaveTemplateDialogState extends ConsumerState<_SaveTemplateDialog> {
  late final _name = TextEditingController(text: widget.trip.name);
  late final _kinds = {for (final k in ChecklistKind.values) if (widget.trip.checklistOf(k).isNotEmpty) k};
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Lista modello che ha già lo stesso nome (maiuscole a parte): salvando si sostituisce.
  ChecklistTemplate? _sameName(List<ChecklistTemplate>? templates) {
    final name = _name.text.trim().toLowerCase();
    return templates?.where((t) => t.name.toLowerCase() == name).firstOrNull;
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final items = [
      for (final kind in ChecklistKind.values)
        if (_kinds.contains(kind))
          for (final item in widget.trip.checklistOf(kind)) ChecklistTemplateItem.fromTripItem(item, widget.trip.startDate),
    ];
    if (name.isEmpty || items.isEmpty) {
      setState(() => _error = name.isEmpty ? l10n.templatesErrName : l10n.templatesErrLists);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final repository = ref.read(checklistTemplatesRepositoryProvider);
    try {
      final existing = _sameName(ref.read(checklistTemplatesProvider).value);
      existing == null ? await repository.create(name, items) : await repository.update(existing.id, name, items);
      ref.invalidate(checklistTemplatesProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      showMessage(context, l10n.templatesSaved(name));
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final replace = _sameName(ref.watch(checklistTemplatesProvider).value) != null;
    return AlertDialog(
      title: Text(l10n.templatesSaveAs),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const Key('template-name'),
                controller: _name,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: l10n.templatesName,
                  counterText: '',
                  helperText: replace ? l10n.templatesReplaceHint : null,
                  helperMaxLines: 2,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              Text(l10n.templatesSaveLists, style: textTheme.labelLarge?.copyWith(color: AppColors.muted)),
              for (final kind in ChecklistKind.values)
                CheckboxListTile(
                  key: Key('template-kind-${kind.apiName}'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _kinds.contains(kind),
                  onChanged: widget.trip.checklistOf(kind).isEmpty
                      ? null
                      : (on) => setState(() => on == true ? _kinds.add(kind) : _kinds.remove(kind)),
                  title: Text(kind == ChecklistKind.todo
                      ? l10n.templatesTodoCount(widget.trip.checklistOf(kind).length)
                      : l10n.templatesPackingCount(widget.trip.checklistOf(kind).length)),
                ),
              const SizedBox(height: 8),
              Text(l10n.templatesSaveNote, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
              if (_error != null) ...[const SizedBox(height: 12), Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error))],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(
          key: const Key('template-save'),
          onPressed: _busy ? null : _save,
          child: Text(replace ? l10n.templatesReplace : l10n.commonSave),
        ),
      ],
    );
  }
}

/// Elenco delle proprie liste modello, con modifica ed eliminazione.
Future<void> showTemplatesSheet(BuildContext context) => showAdaptiveSheet<void>(context, builder: (_) => const _TemplatesSheet());

class _TemplatesSheet extends ConsumerWidget {
  const _TemplatesSheet();

  Future<void> _delete(BuildContext context, WidgetRef ref, ChecklistTemplate template) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.templatesDeleteConfirm(template.name)),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.errorFill),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(checklistTemplatesRepositoryProvider).delete(template.id);
      ref.invalidate(checklistTemplatesProvider);
      if (context.mounted) showMessage(context, l10n.templatesDeleted(template.name));
    } on ApiException catch (e) {
      if (context.mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Theme.of(context).dialogTheme.backgroundColor ?? AppColors.surface,
      appBar: AppBar(
        title: Text(l10n.templatesTitle),
        automaticallyImplyLeading: false,
        leading: IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
        actions: [
          // Sul telefono basta l'icona: il titolo resta leggibile.
          if (MediaQuery.sizeOf(context).width < Breakpoints.medium)
            IconButton(key: const Key('template-new'), tooltip: l10n.templatesNew, onPressed: () => showTemplateEditor(context), icon: const Icon(Icons.add))
          else
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                key: const Key('template-new'),
                onPressed: () => showTemplateEditor(context),
                icon: const Icon(Icons.add),
                label: Text(l10n.templatesNew),
              ),
            ),
        ],
      ),
      body: _TemplatesLoader(
        builder: (templates) => ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Text(templates.isEmpty ? l10n.templatesEmpty : l10n.templatesIntro, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
            ),
            for (final template in templates)
              ListTile(
                key: Key('template-${template.id}'),
                contentPadding: const EdgeInsets.only(left: 20, right: 8),
                leading: Icon(Icons.bookmark_outline, color: AppColors.water),
                title: Text(template.name),
                subtitle: Text(templateCounts(template)),
                onTap: () => showTemplateEditor(context, template: template),
                trailing: IconButton(
                  tooltip: l10n.templatesDelete,
                  onPressed: () => _delete(context, ref, template),
                  icon: const Icon(Icons.delete_outline),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Lista modello nuova o da modificare: nome e voci, divise fra cose da fare e bagagli.
Future<void> showTemplateEditor(BuildContext context, {ChecklistTemplate? template}) =>
    showAdaptiveSheet<void>(context, builder: (_) => _TemplateEditor(template: template));

class _TemplateEditor extends ConsumerStatefulWidget {
  const _TemplateEditor({required this.template});

  final ChecklistTemplate? template;

  @override
  ConsumerState<_TemplateEditor> createState() => _TemplateEditorState();
}

class _TemplateEditorState extends ConsumerState<_TemplateEditor> {
  late final _name = TextEditingController(text: widget.template?.name ?? '');
  late final _items = [...?widget.template?.items];
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _editItem({ChecklistTemplateItem? item, ChecklistKind kind = ChecklistKind.todo}) async {
    final edited = await showDialog<ChecklistTemplateItem>(context: context, builder: (_) => _TemplateItemDialog(item: item, kind: kind));
    if (edited == null || !mounted) return;
    setState(() {
      final index = item == null ? -1 : _items.indexOf(item);
      if (index >= 0) {
        _items[index] = edited;
      } else {
        _items.add(edited);
      }
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _items.isEmpty) {
      setState(() => _error = name.isEmpty ? l10n.templatesErrName : l10n.templatesErrItems);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final repository = ref.read(checklistTemplatesRepositoryProvider);
    try {
      final template = widget.template;
      template == null ? await repository.create(name, _items) : await repository.update(template.id, name, _items);
      ref.invalidate(checklistTemplatesProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      showMessage(context, l10n.templatesSaved(name));
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodySmall?.copyWith(color: AppColors.muted);

    Widget tile(ChecklistTemplateItem item) {
      final details = [
        if (item.perPerson) l10n.checklistPerPerson,
        if (item.dueDaysBefore case final days?) days >= 0 ? l10n.templatesDueBefore(days) : l10n.templatesDueAfter(-days),
        ?item.notes,
      ];
      return InkWell(
        onTap: () => _editItem(item: item),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 10, 8, 10),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.contour, width: 0.5))),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.text, style: textTheme.bodyLarge),
                    for (final detail in details) ...[const SizedBox(height: 2), Text(detail, style: muted)],
                  ],
                ),
              ),
              IconButton(tooltip: l10n.commonDelete, onPressed: () => setState(() => _items.remove(item)), icon: const Icon(Icons.close)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).dialogTheme.backgroundColor ?? AppColors.surface,
      appBar: AppBar(
        title: Text(widget.template == null ? l10n.templatesNew : l10n.templatesEdit),
        automaticallyImplyLeading: false,
        leading: IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(key: const Key('template-editor-save'), onPressed: _busy ? null : _save, child: Text(l10n.commonSave)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: TextField(
              key: const Key('template-editor-name'),
              controller: _name,
              autofocus: widget.template == null,
              maxLength: 80,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l10n.templatesName, counterText: ''),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error)),
            ),
          for (final kind in ChecklistKind.values) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Row(
                children: [
                  Icon(kind == ChecklistKind.todo ? Icons.task_alt : Icons.luggage_outlined, color: AppColors.water, size: 20),
                  const SizedBox(width: 8),
                  Text(kind.label, style: textTheme.titleMedium),
                ],
              ),
            ),
            for (final item in _items.where((i) => i.kind == kind)) tile(item),
            if (!_items.any((i) => i.kind == kind))
              Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 4), child: Text(l10n.templatesNoItems, style: muted)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: Key('template-add-${kind.apiName}'),
                  onPressed: () => _editItem(kind: kind),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.templatesAddItem),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Voce di una lista modello: testo, note, "per ognuno" (bagagli) e scadenza in giorni prima della partenza (da fare).
class _TemplateItemDialog extends StatefulWidget {
  const _TemplateItemDialog({required this.item, required this.kind});

  final ChecklistTemplateItem? item;
  final ChecklistKind kind;

  @override
  State<_TemplateItemDialog> createState() => _TemplateItemDialogState();
}

class _TemplateItemDialogState extends State<_TemplateItemDialog> {
  late final _text = TextEditingController(text: widget.item?.text ?? '');
  late final _notes = TextEditingController(text: widget.item?.notes ?? '');
  late final _days = TextEditingController(text: widget.item?.dueDaysBefore?.toString() ?? '');
  late var _kind = widget.item?.kind ?? widget.kind;
  late var _perPerson = widget.item?.perPerson ?? false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    _notes.dispose();
    _days.dispose();
    super.dispose();
  }

  void _save() {
    final text = _text.text.trim();
    final daysText = _days.text.trim();
    final days = daysText.isEmpty ? null : int.tryParse(daysText);
    final daysValid = daysText.isEmpty ||
        days != null && days >= ChecklistTemplateItem.minDueDaysBefore && days <= ChecklistTemplateItem.maxDueDaysBefore;
    if (text.isEmpty || _kind == ChecklistKind.todo && !daysValid) {
      setState(() => _error = text.isEmpty ? l10n.checklistErrText : l10n.templatesErrDays);
      return;
    }
    final notes = _notes.text.trim();
    Navigator.of(context).pop(ChecklistTemplateItem(
      kind: _kind,
      text: text,
      notes: notes.isEmpty ? null : notes,
      perPerson: _kind == ChecklistKind.packing && _perPerson,
      dueDaysBefore: _kind == ChecklistKind.todo ? days : null,
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.item == null ? l10n.checklistNew : l10n.checklistEdit),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<ChecklistKind>(
                  showSelectedIcon: false,
                  segments: [for (final k in ChecklistKind.values) ButtonSegment(value: k, label: Text(k.label))],
                  selected: {_kind},
                  onSelectionChanged: (s) => setState(() => _kind = s.single),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const Key('template-item-text'),
                  controller: _text,
                  autofocus: widget.item == null,
                  maxLength: 200,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(labelText: l10n.checklistText, counterText: ''),
                ),
                if (_kind == ChecklistKind.packing)
                  SwitchListTile(
                    key: const Key('template-item-per-person'),
                    contentPadding: EdgeInsets.zero,
                    value: _perPerson,
                    onChanged: (on) => setState(() => _perPerson = on),
                    title: Text(l10n.checklistPerPerson),
                    subtitle: Text(l10n.checklistPerPersonHint),
                  )
                else ...[
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('template-item-days'),
                    controller: _days,
                    keyboardType: const TextInputType.numberWithOptions(signed: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^-?\d{0,3}'))],
                    decoration: InputDecoration(labelText: l10n.templatesDueDays, helperText: l10n.templatesDueDaysHint, helperMaxLines: 2),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  key: const Key('template-item-notes'),
                  controller: _notes,
                  maxLength: 500,
                  minLines: 1,
                  maxLines: 4,
                  decoration: InputDecoration(labelText: l10n.fieldNotes, counterText: ''),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.error)),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
          FilledButton(key: const Key('template-item-save'), onPressed: _save, child: Text(l10n.commonSave)),
        ],
      );
}
