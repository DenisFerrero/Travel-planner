import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/application/auth_controller.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';

Future<void> showMembersDialog(BuildContext context, String tripId) => showDialog<void>(
  context: context,
  builder: (_) => MembersDialog(tripId: tripId),
);

/// Partecipanti del viaggio. Il proprietario aggiunge persone già registrate e ne cambia il ruolo;
/// gli altri possono uscire dal viaggio.
class MembersDialog extends ConsumerStatefulWidget {
  const MembersDialog({super.key, required this.tripId});

  final String tripId;

  @override
  ConsumerState<MembersDialog> createState() => _MembersDialogState();
}

class _MembersDialogState extends ConsumerState<MembersDialog> {
  final _email = TextEditingController();
  var _role = TripRole.editor;
  var _busy = false;
  String? _emailError;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  TripController get _controller => ref.read(tripControllerProvider(widget.tripId).notifier);

  Future<void> _add() async {
    setState(() {
      _busy = true;
      _emailError = null;
      _error = null;
    });
    final error = await _controller.mutate((r) => r.addMember(widget.tripId, _email.text.trim(), _role));
    if (!mounted) return;
    if (error == null) _email.clear();
    setState(() {
      _emailError = error;
      _busy = false;
    });
  }

  Future<void> _changeRole(TripMember member, TripRole role) async {
    final error = await _controller.mutate((r) => r.changeMemberRole(widget.tripId, member.userId, role));
    if (mounted) setState(() => _error = error);
  }

  Future<void> _remove(TripMember member, {required bool self}) async {
    setState(() => _error = null);
    try {
      await ref.read(tripsRepositoryProvider).removeMember(widget.tripId, member.userId);
      ref.invalidate(tripsProvider);
      if (!mounted) return;
      if (self) {
        Navigator.of(context).pop();
        context.go('/trips');
      } else {
        ref.invalidate(tripControllerProvider(widget.tripId));
      }
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(tripControllerProvider(widget.tripId)).value;
    final auth = ref.watch(authControllerProvider);
    final currentUserId = auth is Authenticated ? auth.user.id : null;
    final textTheme = Theme.of(context).textTheme;
    if (trip == null) {
      return const AlertDialog(
        content: SizedBox(height: 80, child: Center(child: CircularProgressIndicator())),
      );
    }
    final isOwner = trip.role.isOwner;

    return AlertDialog(
      title: Text(l10n.membersTitle),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.membersIntro,
                style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              for (final member in trip.members)
                _MemberRow(
                  member: member,
                  isSelf: member.userId == currentUserId,
                  canManage: isOwner,
                  onRole: (role) => _changeRole(member, role),
                  onRemove: () => _remove(member, self: member.userId == currentUserId),
                ),
              if (_error != null) ...[const SizedBox(height: 8), Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error))],
              if (isOwner) ...[
                const SizedBox(height: 20),
                Text(l10n.membersAddPerson, style: textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(l10n.membersNeedsAccount, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('member-email-field'),
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  onSubmitted: (_) => _add(),
                  decoration: InputDecoration(labelText: l10n.fieldEmail, errorText: _emailError, errorMaxLines: 3),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<TripRole>(
                  initialValue: _role,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.fieldRole),
                  items: [for (final r in TripRole.values) DropdownMenuItem(value: r, child: Text(r.label))],
                  onChanged: (value) => setState(() => _role = value ?? _role),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(onPressed: _busy ? null : _add, icon: const Icon(Icons.person_add_alt_1, size: 20), label: Text(l10n.membersAdd)),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonClose))],
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.isSelf, required this.canManage, required this.onRole, required this.onRemove});

  final TripMember member;
  final bool isSelf;
  final bool canManage;
  final ValueChanged<TripRole> onRole;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final roleLabel = Text(member.role.label, style: textTheme.labelMedium?.copyWith(color: AppColors.water));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: AppColors.water,
            child: Text(
              member.initials,
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(isSelf ? l10n.membersYou(member.displayName) : member.displayName, style: textTheme.titleMedium, overflow: TextOverflow.ellipsis),
                Text(
                  member.email,
                  style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
                  overflow: TextOverflow.ellipsis,
                ),
                if (canManage)
                  PopupMenuButton<Object>(
                    tooltip: l10n.membersChangeRole(member.displayName),
                    onSelected: (value) => value is TripRole ? onRole(value) : onRemove(),
                    itemBuilder: (_) => [
                      for (final r in TripRole.values) CheckedPopupMenuItem(value: r, checked: r == member.role, child: Text(r.label)),
                      const PopupMenuDivider(),
                      PopupMenuItem(value: 'remove', child: Text(isSelf ? l10n.membersLeave : l10n.membersRemove)),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          roleLabel,
                          const Icon(Icons.arrow_drop_down, color: AppColors.muted),
                        ],
                      ),
                    ),
                  )
                else
                  Padding(padding: const EdgeInsets.only(top: 4), child: roleLabel),
              ],
            ),
          ),
          if (!canManage && isSelf) TextButton(onPressed: onRemove, child: Text(l10n.membersLeaveShort)),
        ],
      ),
    );
  }
}
