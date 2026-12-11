import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/business_model/business_model.dart';
import 'package:loomia/core/ui/form_error.dart';
import 'package:loomia/core/ui/labeled_field.dart';
import 'package:loomia/core/ui/loomia_dialog.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:loomia/features/messages/presentation/message_templates_controller.dart';
import 'package:loomia/features/workflows/domain/event_workflow.dart';
import 'package:loomia/features/workflows/domain/workflow.dart';
import 'package:loomia/features/workflows/presentation/event_workflows_controller.dart';
import 'package:loomia/features/workflows/presentation/workflows_controller.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// What the step sheet saves: a trimmed label, 0 to 365 days, a trimmed
/// note or null, and whether ticking it counts a loyalty setup.
/// [eventWorkflowId] makes it an event step (#315).
typedef StepDraft = ({
  String label,
  int days,
  String? note,
  bool loyaltySetup,
  String? eventWorkflowId,
  String? messageTemplateId,
});

/// Edits the step at [index] of [workflow], or adds one at the end when
/// [index] is null. The sheet reads its own `ref`, so it does not depend on
/// the editor under it staying mounted.
Future<void> showStepSheet(
  BuildContext context,
  Workflow workflow, {
  int? index,
}) {
  final step = index == null ? null : workflow.steps[index];
  return LoomiaDialog.show<void>(
    context,
    (_) => Consumer(
      builder: (context, ref, _) => StepForm(
        model: ref.watch(accountProvider)?.businessModel ?? BusinessModel.other,
        offersLoyalty: workflow.stage != Stage.prospect,
        eventTypes: ref
            .watch(eventWorkflowsProvider(ref.watch(accountProvider)?.email))
            .value,
        templates: ref
            .watch(messageTemplatesProvider(ref.watch(accountProvider)?.email))
            .value,
        number: (index ?? workflow.steps.length) + 1,
        step: step,
        loopOthers: workflow.repeats
            ? [
                for (final other in workflow.steps)
                  if (other.id != step?.id) other,
              ]
            : null,
        onSave: (draft) => editWorkflows(
          ref,
          (repository) => step == null
              ? repository.addStep(
                  workflow.id,
                  label: draft.label,
                  days: draft.days,
                  note: draft.note,
                  position: positionAt(workflow.steps, workflow.steps.length),
                  loyaltySetup: draft.loyaltySetup,
                  eventWorkflowId: draft.eventWorkflowId,
                  messageTemplateId: draft.messageTemplateId,
                )
              : repository.updateStep(
                  step.id,
                  label: draft.label,
                  days: draft.days,
                  note: draft.note,
                  loyaltySetup: draft.loyaltySetup,
                  eventWorkflowId: draft.eventWorkflowId,
                  messageTemplateId: draft.messageTemplateId,
                ),
        ),
        onRemove: step == null
            ? null
            : () => editWorkflows(
                ref,
                (repository) => repository.removeStep(step.id),
              ),
      ),
    ),
  );
}

/// One step's form, fed its callbacks, which throw `PeopleFailure`. Pops
/// itself once one succeeds; keeps what was typed when one fails. Also what
/// the preview shows.
class StepForm extends StatefulWidget {
  const StepForm({
    required this.model,
    required this.offersLoyalty,
    required this.number,
    required this.onSave,
    this.eventTypes,
    this.templates,
    this.step,
    this.loopOthers,
    this.onRemove,
    super.key,
  });

  /// Words for the loyalty switch's hint.
  final BusinessModel model;

  /// A prospect is no customer yet, so their steps never set up loyalty.
  final bool offersLoyalty;

  /// From 1. Step 1 counts from the start, the others from the one before.
  final int number;

  /// What an event step can plan; null while loading, and then the Event
  /// row waits.
  final List<EventWorkflow>? eventTypes;

  /// What the step's Message button can open (#628); null while loading,
  /// and then the row waits.
  final List<MessageTemplate>? templates;

  /// The step edited; null adds one.
  final WorkflowStep? step;

  /// The workflow's other steps when it starts over (#296); null when it
  /// ends. Saving or removing must leave them `canRepeat`.
  final List<WorkflowStep>? loopOthers;
  final Future<void> Function(StepDraft draft) onSave;

  /// Editing only.
  final Future<void> Function()? onRemove;

  @override
  State<StepForm> createState() => _StepFormState();
}

class _StepFormState extends State<StepForm> {
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(text: widget.step?.label);
  // A new step 1 is usually done on the day; a later one the day after.
  late final _days = TextEditingController(
    text: '${widget.step?.days ?? (widget.number == 1 ? 0 : 1)}',
  );
  late final _note = TextEditingController(text: widget.step?.note);
  late bool _loyalty = widget.step?.loyaltySetup ?? false;
  late String? _eventType = widget.step?.eventWorkflowId;
  late String? _template = widget.step?.messageTemplateId;
  bool _saving = false;
  PeopleFailure? _failure;

  /// Removing would leave a loop of zero days.
  bool _refused = false;

  @override
  void dispose() {
    _label.dispose();
    _days.dispose();
    _note.dispose();
    super.dispose();
  }

  static int? _parseDays(String text) {
    final days = int.tryParse(text);
    return days != null && days >= 0 && days <= 365 ? days : null;
  }

  /// Whether [days] on this step keeps a repeating workflow above zero days.
  bool _loops(int days) {
    final others = widget.loopOthers;
    return others == null || days >= 1 || canRepeat(others);
  }

  void _remove(Future<void> Function() remove) {
    final others = widget.loopOthers;
    if (others != null && others.isNotEmpty && !canRepeat(others)) {
      setState(() => _refused = true);
      return;
    }
    unawaited(_run(remove));
  }

  Future<void> _run(Future<void> Function() write) async {
    // A second tap can land before the frame that disables the buttons.
    if (_saving) return;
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

  void _save() {
    if (_saving || !_form.currentState!.validate()) return;
    final note = _note.text.trim();
    unawaited(
      _run(
        () => widget.onSave((
          label: _label.text.trim(),
          days: int.parse(_days.text),
          note: note.isEmpty ? null : note,
          loyaltySetup: _loyalty,
          eventWorkflowId: _eventType,
          messageTemplateId: _template,
        )),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    final failure = _failure;
    final remove = widget.onRemove;
    final first = widget.number == 1;
    final days = _parseDays(_days.text);

    return Form(
      key: _form,
      child: LoomiaDialog(
        title: widget.step == null
            ? l10n.stepNew
            : l10n.stepTitle(widget.number),
        actions: [
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(material.saveButtonLabel),
          ),
        ],
        titleAction: remove == null
            ? null
            : DeleteAction(
                tooltip: l10n.stepRemove,
                onPressed: _saving ? null : () => _remove(remove),
              ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.ms,
          children: [
            if (failure != null) FormError(peopleFailureCopy(l10n, failure)),
            if (_refused) FormError(l10n.workflowRepeatsStepError),
            LabeledField(
              label: l10n.stepLabel,
              child: TextFormField(
                controller: _label,
                autofocus: widget.step == null,
                textCapitalization: TextCapitalization.sentences,
                validator: (value) => (value ?? '').trim().isEmpty
                    ? l10n.stepLabelRequired
                    : null,
              ),
            ),
            LabeledField(
              label: first
                  ? l10n.stepDaysAfterStart
                  : l10n.stepDaysAfterPrevious,
              child: TextFormField(
                controller: _days,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                // The hint follows what is typed.
                onChanged: (_) => setState(() {}),
                validator: (value) => switch (_parseDays(value ?? '')) {
                  null => l10n.stepDaysInvalid,
                  final days when !_loops(days) =>
                    l10n.workflowRepeatsStepError,
                  _ => null,
                },
                decoration: InputDecoration(
                  helperText: days == null
                      ? null
                      : first
                      ? l10n.stepDueAfterStart(days)
                      : l10n.stepDueAfterPrevious(days, widget.number - 1),
                  helperMaxLines: 2,
                ),
              ),
            ),
            LabeledField(
              label: l10n.stepNote,
              child: TextFormField(
                controller: _note,
                minLines: 2,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
              ),
            ),
            ?_eventRow(l10n),
            ?_templateRow(l10n),
            // A plain switch row, like the editor's default switch, not the
            // outlined box of the Figma frame: one switch style in the app.
            if (widget.offersLoyalty)
              SwitchListTile(
                value: _loyalty,
                title: Text(l10n.stepLoyalty),
                subtitle: Text(l10n.stepLoyaltyHint(widget.model.name)),
                contentPadding: EdgeInsets.zero,
                onChanged: _saving
                    ? null
                    : (on) => setState(() => _loyalty = on),
              ),
          ],
        ),
      ),
    );
  }

  /// Which event an event step plans: None, or a type. Hidden with no types;
  /// disabled while they load or the step saves.
  Widget? _eventRow(AppLocalizations l10n) {
    final types = widget.eventTypes;
    if (types != null && types.isEmpty && _eventType == null) return null;
    // A type not (yet) in the list shows as None; saving keeps it.
    final current = types != null && types.any((t) => t.id == _eventType)
        ? _eventType
        : null;
    Widget item(String text) => Text(text, overflow: TextOverflow.ellipsis);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.stepEvent),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 200),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String?>(
            value: current,
            isExpanded: true,
            style: AppTheme.rowDropdown(context),
            items: [
              DropdownMenuItem<String?>(child: item(l10n.stepEventNone)),
              for (final type in types ?? const <EventWorkflow>[])
                DropdownMenuItem<String?>(
                  value: type.id,
                  child: item(type.name),
                ),
            ],
            onChanged: types == null || _saving
                ? null
                : (id) => setState(() => _eventType = id),
          ),
        ),
      ),
    );
  }

  /// Which template the step's Message button opens (#628): None, or one.
  /// Hidden with no templates; disabled while they load or the step saves.
  Widget? _templateRow(AppLocalizations l10n) {
    final templates = widget.templates;
    if (templates != null && templates.isEmpty && _template == null) {
      return null;
    }
    // A template not (yet) in the list shows as None; saving keeps it.
    final current = findTemplate(templates ?? const [], _template)?.id;
    Widget item(String text) => Text(text, overflow: TextOverflow.ellipsis);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.stepMessageTemplate),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 200),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String?>(
            value: current,
            isExpanded: true,
            style: AppTheme.rowDropdown(context),
            items: [
              DropdownMenuItem<String?>(
                child: item(l10n.stepMessageTemplateNone),
              ),
              for (final template in templates ?? const <MessageTemplate>[])
                DropdownMenuItem<String?>(
                  value: template.id,
                  child: item(template.name),
                ),
            ],
            onChanged: templates == null || _saving
                ? null
                : (id) => setState(() => _template = id),
          ),
        ),
      ),
    );
  }
}
