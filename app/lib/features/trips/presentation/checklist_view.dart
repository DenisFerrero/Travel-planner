import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/dates.dart';
import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import '../../home/travel_documents.dart';
import 'checklist_templates_view.dart';

/// Liste condivise del viaggio: cose da fare e bagagli. Su schermi larghi una accanto all'altra.
class ChecklistView extends StatefulWidget {
  const ChecklistView({super.key, required this.trip, required this.me});

  final Trip trip;

  /// Utente collegato: le voci "per ognuno" mostrano la sua spunta.
  final String? me;

  @override
  State<ChecklistView> createState() => _ChecklistViewState();
}

class _ChecklistViewState extends State<ChecklistView> {
  var _kind = ChecklistKind.todo;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= Breakpoints.expanded) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final kind in ChecklistKind.values) ...[
            if (kind != ChecklistKind.values.first) const VerticalDivider(width: 1),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: _ChecklistColumn(
                    trip: widget.trip,
                    me: widget.me,
                    kind: kind,
                    showTitle: true,
                    // Le liste modello valgono per entrambe: il menu sta a destra, sul titolo dei bagagli.
                    trailing: kind == ChecklistKind.values.last ? ChecklistTemplatesMenu(trip: widget.trip, showLabel: true) : null,
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    }
    final compact = width < Breakpoints.medium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 16, compact ? 4 : 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SegmentedButton<ChecklistKind>(
                    key: const Key('checklist-kind'),
                    showSelectedIcon: false,
                    segments: [
                      for (final kind in ChecklistKind.values)
                        ButtonSegment(
                          value: kind,
                          icon: Icon(kind == ChecklistKind.todo ? Icons.task_alt : Icons.luggage_outlined, size: 18),
                          label: Text(kind.label),
                        ),
                    ],
                    selected: {_kind},
                    onSelectionChanged: (s) => setState(() => _kind = s.single),
                  ),
                ),
              ),
              ChecklistTemplatesMenu(trip: widget.trip),
            ],
          ),
        ),
        Expanded(child: _ChecklistColumn(key: ValueKey(_kind), trip: widget.trip, me: widget.me, kind: _kind, showTitle: false)),
      ],
    );
  }
}

/// Sopra i bagagli: la franchigia di ogni biglietto che la indica e, con un volo, la proposta dei liquidi in busta
/// (finché non c'è una voce che li nomina).
class _PackingHints extends StatelessWidget {
  const _PackingHints({required this.trip, required this.items, required this.enabled, required this.onAdd});

  final Trip trip;
  final List<ChecklistItem> items;
  final bool enabled;
  final ValueChanged<String> onAdd;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final tickets = [for (final j in trip.journeys) for (final l in j.legs) if (l.isTicketed) l];
    final allowances = [for (final l in tickets) if (l.baggageAllowance != null) l];
    final liquid = l10n.packingLiquidsWord.toLowerCase();
    final suggestLiquids = tickets.any((l) => l.kind == JourneyLegKind.flight) && !items.any((i) => i.text.toLowerCase().contains(liquid));
    if (allowances.isEmpty && !suggestLiquids) return const SizedBox.shrink();
    return Container(
      key: const Key('packing-hints'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (allowances.isNotEmpty) ...[
            Text(l10n.packingAllowances, style: textTheme.titleSmall),
            const SizedBox(height: 4),
            for (final l in allowances)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: InfoChip(icon: l.kind.icon, label: '${l.title}: ${l.baggageAllowance}', wrap: true),
              ),
          ],
          if (suggestLiquids) ...[
            if (allowances.isNotEmpty) const SizedBox(height: 8),
            ActionChip(
              key: const Key('packing-liquids'),
              avatar: const Icon(Icons.water_drop_outlined, size: 18),
              label: Text(l10n.packingLiquidsAdd),
              onPressed: enabled ? () => onAdd(l10n.packingLiquids) : null,
            ),
          ],
        ],
      ),
    );
  }
}

/// Una lista: avanzamento, campo per aggiungere e voci riordinabili.
class _ChecklistColumn extends ConsumerStatefulWidget {
  const _ChecklistColumn({super.key, required this.trip, required this.me, required this.kind, required this.showTitle, this.trailing});

  final Trip trip;
  final String? me;
  final ChecklistKind kind;
  final bool showTitle;

  /// In fondo alla riga del titolo.
  final Widget? trailing;

  @override
  ConsumerState<_ChecklistColumn> createState() => _ChecklistColumnState();
}

class _ChecklistColumnState extends ConsumerState<_ChecklistColumn> {
  final _add = TextEditingController();
  var _busy = false;

  Trip get trip => widget.trip;

  @override
  void dispose() {
    _add.dispose();
    super.dispose();
  }

  TripController get _controller => ref.read(tripControllerProvider(trip.id).notifier);

  Future<void> _quickAdd() async {
    final text = _add.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() => _busy = true);
    final error = await _controller.mutate((r) => r.createChecklistItem(trip.id, ChecklistDraft(kind: widget.kind, text: text)));
    if (!mounted) return;
    setState(() => _busy = false);
    if (error == null) {
      _add.clear();
    } else {
      showMessage(context, error);
    }
  }

  /// Voce proposta (es. i liquidi in busta con un volo), aggiunta così com'è.
  Future<void> _addSuggested(String text) async {
    setState(() => _busy = true);
    final error = await _controller.mutate((r) => r.createChecklistItem(trip.id, ChecklistDraft(kind: ChecklistKind.packing, text: text)));
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) showMessage(context, error);
  }

  Future<void> _toggle(ChecklistItem item) async {
    final me = widget.me;
    if (me == null) return;
    final error = await _controller.mutate((r) => r.setChecklistDone(trip.id, item.id, me, !item.doneFor(me)));
    if (error != null && mounted) showMessage(context, error);
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    final error = await _controller.reorderChecklist(widget.kind, oldIndex, newIndex);
    if (error != null && mounted) showMessage(context, error);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final items = trip.checklistOf(widget.kind);
    final done = items.where((i) => i.doneFor(widget.me)).length;
    final canEdit = trip.role.canEdit;
    final padding = compact ? 16.0 : 24.0;

    Widget progress({bool ellipsis = false}) => Text(
          l10n.checklistProgress(done, items.length),
          key: Key('checklist-progress-${widget.kind.apiName}'),
          maxLines: ellipsis ? 1 : null,
          overflow: ellipsis ? TextOverflow.ellipsis : null,
          style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
        );

    final header = Padding(
      padding: EdgeInsets.fromLTRB(padding, widget.showTitle ? 24 : 16, padding, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            // Stessa altezza nelle due colonne, anche dove c'è il pulsante delle liste modello.
            constraints: BoxConstraints(minHeight: widget.showTitle ? 40 : 0),
            child: Row(
              children: [
                if (widget.showTitle) ...[
                  Icon(widget.kind == ChecklistKind.todo ? Icons.task_alt : Icons.luggage_outlined, color: AppColors.water),
                  const SizedBox(width: 10),
                  Text(widget.kind.label, style: textTheme.titleLarge),
                  const SizedBox(width: 12),
                ],
                if (widget.trailing case final trailing?) ...[
                  // Il pulsante resta intero: se manca spazio si accorcia l'avanzamento.
                  Expanded(child: items.isEmpty ? const SizedBox.shrink() : progress(ellipsis: true)),
                  trailing,
                ] else if (items.isNotEmpty)
                  progress(),
              ],
            ),
          ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: done / items.length, minHeight: 6, color: AppColors.water, backgroundColor: AppColors.contour.withValues(alpha: 0.5)),
            ),
          ],
          if (widget.kind == ChecklistKind.packing) ...[
            DocumentWarnings(trip: trip, margin: const EdgeInsets.only(top: 12)),
            _PackingHints(trip: trip, items: items, enabled: canEdit && !_busy, onAdd: _addSuggested),
          ],
          if (canEdit) ...[
            const SizedBox(height: 16),
            TextField(
              key: Key('checklist-add-${widget.kind.apiName}'),
              controller: _add,
              enabled: !_busy,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 200,
              decoration: InputDecoration(
                hintText: widget.kind == ChecklistKind.todo ? l10n.checklistAddTodo : l10n.checklistAddPacking,
                counterText: '',
                prefixIcon: const Icon(Icons.add),
                suffixIcon: IconButton(
                  key: Key('checklist-details-${widget.kind.apiName}'),
                  tooltip: l10n.checklistMoreDetails,
                  icon: const Icon(Icons.tune),
                  onPressed: () async {
                    await showChecklistItemDialog(context, trip, kind: widget.kind, text: _add.text);
                    _add.clear();
                  },
                ),
              ),
              onSubmitted: (_) => _quickAdd(),
            ),
          ],
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Text(
                !canEdit
                    ? l10n.checklistEmptyReadOnly
                    : widget.kind == ChecklistKind.todo
                        ? l10n.checklistEmptyTodo
                        : l10n.checklistEmptyPacking,
                style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
              ),
            ),
          if (items.isEmpty && canEdit)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: Key('checklist-use-template-${widget.kind.apiName}'),
                  style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                  onPressed: () => showUseTemplateSheet(context, trip),
                  icon: const Icon(Icons.bookmarks_outlined, size: 18),
                  label: Text(l10n.templatesUse),
                ),
              ),
            ),
        ],
      ),
    );

    return ReorderableListView.builder(
      header: header,
      padding: const EdgeInsets.only(bottom: 32),
      buildDefaultDragHandles: false,
      itemCount: items.length,
      onReorderItem: _reorder,
      itemBuilder: (context, index) => _ChecklistTile(
        key: ValueKey(items[index].id),
        trip: trip,
        item: items[index],
        index: index,
        me: widget.me,
        padding: padding,
        onToggle: () => _toggle(items[index]),
      ),
    );
  }
}

class _ChecklistTile extends StatelessWidget {
  const _ChecklistTile({
    super.key,
    required this.trip,
    required this.item,
    required this.index,
    required this.me,
    required this.padding,
    required this.onToggle,
  });

  final Trip trip;
  final ChecklistItem item;
  final int index;
  final String? me;
  final double padding;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final canEdit = trip.role.canEdit;
    final done = item.doneFor(me);
    // Chi è in sola lettura spunta le proprie voci "per ognuno" e quelle di cui si occupa.
    final canCheck = me != null && (item.perPerson || canEdit || item.assignee?.userId == me);
    final today = DateUtils.dateOnly(DateTime.now());
    final overdue = !done && item.dueDate != null && item.dueDate!.isBefore(today);

    final details = <(IconData, String, Color?)>[
      if (item.perPerson)
        (Icons.groups_outlined, l10n.checklistPerPersonCount(item.checkedBy.where((p) => p.isMember).length, trip.members.length), null),
      if (item.assignee case final a? when !item.perPerson) (Icons.person_outline, l10n.checklistAssignee(a.firstName), null),
      if (item.dueDate case final due?) (Icons.event_outlined, l10n.checklistDue(Fmt.shortDate(due)), overdue ? AppColors.error : null),
      if (item.doneBy case final by? when !item.perPerson) (Icons.check, l10n.checklistDoneBy(by.firstName), null),
    ];

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: canEdit ? () => showChecklistItemDialog(context, trip, item: item) : null,
        child: Container(
          padding: EdgeInsets.fromLTRB(padding - 12, 6, canEdit ? 4 : padding, 6),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.contour, width: 0.5))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(key: Key('check-${item.id}'), value: done, onChanged: canCheck ? (_) => onToggle() : null),
              const SizedBox(width: 4),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.text,
                        style: textTheme.bodyLarge?.copyWith(
                          color: done ? AppColors.muted : null,
                          decoration: done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      if (details.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 12,
                          runSpacing: 2,
                          children: [
                            for (final (icon, text, color) in details)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(icon, size: 15, color: color ?? AppColors.muted),
                                  const SizedBox(width: 4),
                                  Text(text, style: textTheme.bodySmall?.copyWith(color: color ?? AppColors.muted)),
                                ],
                              ),
                          ],
                        ),
                      ],
                      if (item.notes case final notes?) ...[
                        const SizedBox(height: 4),
                        Text(notes, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                      ],
                    ],
                  ),
                ),
              ),
              if (canEdit)
                ReorderableDragStartListener(
                  index: index,
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Icon(Icons.drag_indicator, color: AppColors.muted),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Voce nuova (di [kind], con [text] già scritto) o da modificare.
Future<void> showChecklistItemDialog(BuildContext context, Trip trip, {ChecklistItem? item, ChecklistKind kind = ChecklistKind.todo, String text = ''}) =>
    showAdaptiveSheet<void>(context, builder: (_) => _ChecklistItemDialog(trip: trip, item: item, kind: kind, text: text));

class _ChecklistItemDialog extends ConsumerStatefulWidget {
  const _ChecklistItemDialog({required this.trip, required this.item, required this.kind, required this.text});

  final Trip trip;
  final ChecklistItem? item;
  final ChecklistKind kind;
  final String text;

  @override
  ConsumerState<_ChecklistItemDialog> createState() => _ChecklistItemDialogState();
}

class _ChecklistItemDialogState extends ConsumerState<_ChecklistItemDialog> {
  late final _text = TextEditingController(text: widget.item?.text ?? widget.text.trim());
  late final _notes = TextEditingController(text: widget.item?.notes ?? '');
  late var _kind = widget.item?.kind ?? widget.kind;
  late String? _assignee = widget.item?.assignee?.userId;
  late DateTime? _due = widget.item?.dueDate;
  late var _perPerson = widget.item?.perPerson ?? false;
  // Versione che l'utente ha davanti all'apertura: serve al server per riconoscere le modifiche concorrenti.
  late int? _baseVersion = ref.read(tripControllerProvider(widget.trip.id).notifier).baseVersion;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_text.text.trim().isEmpty) {
      setState(() => _error = l10n.checklistErrText);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final draft = ChecklistDraft(
      kind: _kind,
      text: _text.text,
      notes: _notes.text,
      assigneeUserId: _perPerson && _kind == ChecklistKind.packing ? null : _assignee,
      dueDate: _due,
      perPerson: _perPerson,
    );
    final tripId = widget.trip.id;
    final controller = ref.read(tripControllerProvider(tripId).notifier);
    final error = await controller.mutate((r) => widget.item == null
        ? r.createChecklistItem(tripId, draft)
        : r.updateChecklistItem(tripId, widget.item!.id, draft, baseVersion: _baseVersion));
    if (!mounted) return;
    _baseVersion = controller.baseVersion;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  Future<void> _delete() async {
    setState(() => _busy = true);
    final item = widget.item!;
    final error = await ref.read(tripControllerProvider(widget.trip.id).notifier).mutate((r) => r.deleteChecklistItem(widget.trip.id, item.id));
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      showMessage(context, l10n.checklistDeleted(item.text));
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  Future<void> _pickDue() async {
    final trip = widget.trip;
    final initial = _due ?? addDays(DateTime.now(), 1);
    final first = addDays(trip.startDate, -365);
    final last = addDays(trip.endDate, 60);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : initial.isAfter(last) ? last : initial,
      firstDate: first,
      lastDate: last,
    );
    if (picked != null) setState(() => _due = picked);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final trip = widget.trip;
    final members = trip.members;
    // Chi non partecipa più resta tra le scelte se era già incaricato.
    final assignee = widget.item?.assignee;
    final former = assignee != null && !members.any((m) => m.userId == assignee.userId) ? assignee : null;

    return Scaffold(
      backgroundColor: Theme.of(context).dialogTheme.backgroundColor ?? AppColors.surface,
      appBar: AppBar(
        title: Text(widget.item == null ? l10n.checklistNew : l10n.checklistEdit),
        automaticallyImplyLeading: false,
        leading: IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
        actions: [
          if (widget.item != null)
            IconButton(key: const Key('checklist-delete'), tooltip: l10n.checklistDelete, onPressed: _busy ? null : _delete, icon: const Icon(Icons.delete_outline)),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(key: const Key('checklist-save'), onPressed: _busy ? null : _save, child: Text(l10n.commonSave)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          SegmentedButton<ChecklistKind>(
            key: const Key('checklist-dialog-kind'),
            showSelectedIcon: false,
            segments: [for (final k in ChecklistKind.values) ButtonSegment(value: k, label: Text(k.label))],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.single),
          ),
          const SizedBox(height: 20),
          TextField(
            key: const Key('checklist-text'),
            controller: _text,
            autofocus: widget.item == null && widget.text.trim().isEmpty,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: l10n.checklistText, counterText: ''),
          ),
          if (_kind == ChecklistKind.packing) ...[
            const SizedBox(height: 8),
            SwitchListTile(
              key: const Key('checklist-per-person'),
              contentPadding: EdgeInsets.zero,
              value: _perPerson,
              onChanged: (on) => setState(() => _perPerson = on),
              title: Text(l10n.checklistPerPerson),
              subtitle: Text(l10n.checklistPerPersonHint),
            ),
          ],
          if (_kind == ChecklistKind.todo || !_perPerson) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              key: const Key('checklist-assignee'),
              initialValue: _assignee,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.checklistAssigneeLabel),
              items: [
                DropdownMenuItem(value: null, child: Text(l10n.checklistNobody)),
                for (final m in members) DropdownMenuItem(value: m.userId, child: Text(m.displayName)),
                if (former != null) DropdownMenuItem(value: former.userId, child: Text(former.displayName)),
              ],
              onChanged: (value) => setState(() => _assignee = value),
            ),
          ],
          if (_kind == ChecklistKind.todo) ...[
            const SizedBox(height: 16),
            Text(l10n.checklistDueLabel, style: textTheme.labelLarge?.copyWith(color: AppColors.muted)),
            const SizedBox(height: 6),
            Row(
              children: [
                OutlinedButton.icon(
                  key: const Key('checklist-due'),
                  onPressed: _pickDue,
                  icon: const Icon(Icons.event_outlined),
                  label: Text(_due == null ? l10n.checklistNoDue : Fmt.longDate(_due!)),
                ),
                if (_due != null)
                  IconButton(tooltip: l10n.checklistNoDue, onPressed: () => setState(() => _due = null), icon: const Icon(Icons.close)),
              ],
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            key: const Key('checklist-notes'),
            controller: _notes,
            maxLength: 500,
            minLines: 2,
            maxLines: 5,
            decoration: InputDecoration(labelText: l10n.fieldNotes, counterText: ''),
          ),
          if (_error != null) ...[const SizedBox(height: 16), Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error))],
        ],
      ),
    );
  }
}
