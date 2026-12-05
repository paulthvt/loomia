import 'dart:async';

import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/core/ui/form_error.dart';
import 'package:loomia/core/ui/labeled_field.dart';
import 'package:loomia/core/ui/loomia_dialog.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/features/contacts/presentation/reminder_sheet.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// A step made by a workflow or an event type, changed like any task (#607):
/// its title and day for this person or event only, or skipped. [origin]
/// says where it comes from, [onlyFor] that nothing else changes. Closes
/// once saved or skipped; [onSave] and [onSkip] throw `PeopleFailure`.
Future<void> showStepAction(
  BuildContext context, {
  required String title,
  required DateTime due,
  required String origin,
  required String onlyFor,
  required String skipConfirm,
  required Future<void> Function(String title, DateTime day) onSave,
  required Future<void> Function() onSkip,
  VoidCallback? onOpenPerson,
  String? openLabel,
}) => LoomiaDialog.show<void>(
  context,
  (_) => _StepAction(
    title: title,
    due: due,
    origin: origin,
    onlyFor: onlyFor,
    skipConfirm: skipConfirm,
    onSave: onSave,
    onSkip: onSkip,
    onOpenPerson: onOpenPerson,
    openLabel: openLabel,
  ),
);

class _StepAction extends StatefulWidget {
  const _StepAction({
    required this.title,
    required this.due,
    required this.origin,
    required this.onlyFor,
    required this.skipConfirm,
    required this.onSave,
    required this.onSkip,
    this.onOpenPerson,
    this.openLabel,
  });

  final String title;
  final DateTime due;
  final String origin;
  final String onlyFor;
  final String skipConfirm;
  final Future<void> Function(String title, DateTime day) onSave;
  final Future<void> Function() onSkip;
  final VoidCallback? onOpenPerson;
  final String? openLabel;

  @override
  State<_StepAction> createState() => _StepActionState();
}

class _StepActionState extends State<_StepAction> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.title);
  late DateTime _day = widget.due;
  bool _saving = false;
  PeopleFailure? _failure;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() write) async {
    setState(() {
      _saving = true;
      _failure = null;
    });
    try {
      await write();
      if (mounted) Navigator.pop(context);
    } on PeopleFailure catch (failure) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failure = failure;
        });
      }
    }
  }

  Future<void> _skip() async {
    final l10n = AppLocalizations.of(context);
    final sure = await confirmDestructive(
      context,
      title: widget.skipConfirm,
      action: l10n.stepActionSkipConfirmAction,
    );
    if (sure && mounted) await _run(widget.onSkip);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: LoomiaColors.of(context).textMuted);
    final failure = _failure;
    final open = widget.onOpenPerson;
    return Form(
      key: _form,
      child: LoomiaDialog(
        title: l10n.taskEditTitle,
        actions: [
          TextButton(
            onPressed: _saving ? null : () => unawaited(_skip()),
            child: Text(l10n.stepActionSkip),
          ),
          FilledButton(
            onPressed: _saving
                ? null
                : () {
                    if (!_form.currentState!.validate()) return;
                    unawaited(
                      _run(() => widget.onSave(_title.text.trim(), _day)),
                    );
                  },
            child: Text(MaterialLocalizations.of(context).saveButtonLabel),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.ms,
          children: [
            if (failure != null) FormError(peopleFailureCopy(l10n, failure)),
            Text(widget.origin, style: muted),
            LabeledField(
              label: l10n.taskTitle,
              child: TextFormField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                validator: (value) => (value ?? '').trim().isEmpty
                    ? l10n.taskTitleRequired
                    : null,
              ),
            ),
            ReminderDayField(
              label: l10n.logWhen,
              value: _day,
              onChanged: (day) => setState(() => _day = day),
            ),
            Text(widget.onlyFor, style: muted),
            if (open != null && widget.openLabel != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    open();
                  },
                  child: Text(widget.openLabel!),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
