import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/form_error.dart';
import 'package:loomia/core/ui/labeled_field.dart';
import 'package:loomia/core/ui/load_failed.dart';
import 'package:loomia/core/ui/loomia_dialog.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:loomia/features/messages/domain/placeholders.dart';
import 'package:loomia/features/messages/presentation/message_copy.dart';
import 'package:loomia/features/messages/presentation/message_templates_controller.dart';
import 'package:loomia/features/settings/presentation/widgets/settings_group.dart';
import 'package:loomia/features/workflows/domain/workflow.dart';
import 'package:loomia/features/workflows/presentation/workflows_controller.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// The workflow steps using [template], as (workflow name, 1-based step).
List<(String, int)> templateUses(
  MessageTemplate template,
  List<Workflow> workflows,
) => [
  for (final workflow in workflows)
    for (final (index, step) in workflow.steps.indexed)
      if (step.messageTemplateId == template.id) (workflow.name, index + 1),
];

/// Settings → Message templates (#628): every template with the steps
/// using it, and New template. A row opens the editor.
class MessageTemplatesSettings extends ConsumerWidget {
  const MessageTemplatesSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final owner = ref.watch(accountProvider)?.email;
    final templates = messageTemplatesProvider(owner);
    final state = ref.watch(templates);
    final list = state.value;
    if (list == null) {
      return state.hasError
          ? LoadFailed(
              offline: state.error == PeopleFailure.network,
              title: l10n.nextStepLoadFailed,
              onRetry: () => ref.invalidate(templates),
            )
          : const Center(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: CircularProgressIndicator(),
              ),
            );
    }
    return MessageTemplatesView(
      templates: list,
      workflows: ref.watch(workflowsProvider(owner)).value ?? const [],
      onOpen: (template) => unawaited(showTemplateEditor(context, template)),
      onNew: () => unawaited(showTemplateEditor(context, null)),
    );
  }
}

/// The list itself, fed its data: also what the preview shows.
class MessageTemplatesView extends StatelessWidget {
  const MessageTemplatesView({
    required this.templates,
    required this.workflows,
    required this.onOpen,
    required this.onNew,
    super.key,
  });

  final List<MessageTemplate> templates;
  final List<Workflow> workflows;
  final ValueChanged<MessageTemplate> onOpen;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (templates.isNotEmpty) ...[
          SettingsGroup(
            children: [
              for (final template in templates)
                ListTile(
                  title: Text(template.name),
                  subtitle: switch (templateUses(template, workflows)) {
                    [] => null,
                    final uses => Text(
                      uses
                          .map((use) => l10n.messageTemplateUse(use.$1, use.$2))
                          .join(', '),
                    ),
                  },
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => onOpen(template),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        FilledButton.tonalIcon(
          onPressed: onNew,
          style: AppTheme.tonal(context),
          icon: const Icon(Icons.add_rounded),
          label: Text(l10n.messageTemplateNew),
        ),
      ],
    );
  }
}

/// Creates a template ([template] null), or edits or deletes [template].
Future<void> showTemplateEditor(
  BuildContext context,
  MessageTemplate? template,
) => LoomiaDialog.show<void>(
  context,
  (_) => Consumer(
    builder: (context, ref, _) {
      final owner = ref.watch(accountProvider)?.email;
      final workflows = ref.watch(workflowsProvider(owner)).value ?? const [];
      return TemplateForm(
        template: template,
        uses: template == null ? 0 : templateUses(template, workflows).length,
        onSave: (name, body) => editMessageTemplates(ref, (repository) async {
          if (template == null) {
            await repository.add(name, body);
          } else {
            await repository.update(
              MessageTemplate(id: template.id, name: name, body: body),
            );
          }
        }),
        onDelete: template == null
            ? null
            : () => editMessageTemplates(
                ref,
                (repository) => repository.delete(template.id),
              ),
      );
    },
  ),
);

/// One template's form, fed its callbacks, which throw `PeopleFailure`. The
/// text shows placeholders in the app's words and saves them stored. Pops
/// itself once one succeeds; keeps what was typed when one fails.
class TemplateForm extends StatefulWidget {
  const TemplateForm({
    required this.onSave,
    this.template,
    this.uses = 0,
    this.onDelete,
    super.key,
  });

  final MessageTemplate? template;

  /// How many steps use it, for the delete confirmation.
  final int uses;

  /// Trimmed name and stored body.
  final Future<void> Function(String name, String body) onSave;
  final Future<void> Function()? onDelete;

  @override
  State<TemplateForm> createState() => _TemplateFormState();
}

class _TemplateFormState extends State<TemplateForm> {
  late final _name = TextEditingController(text: widget.template?.name);
  TextEditingController? _body;
  bool _saving = false;
  PeopleFailure? _failure;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _body ??= TextEditingController(
      text: toShown(
        widget.template?.body ?? '',
        placeholderLabels(AppLocalizations.of(context)),
      ),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _body?.dispose();
    super.dispose();
  }

  /// [placeholder] at the cursor, or at the end when the field has none.
  void _insert(String placeholder) {
    final body = _body!;
    final text = body.text;
    final selection = body.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final token = '{$placeholder}';
    body.value = TextEditingValue(
      text: text.replaceRange(start, end, token),
      selection: TextSelection.collapsed(offset: start + token.length),
    );
    setState(() {});
  }

  Future<void> _run(Future<void> Function() write) async {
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

  Future<void> _delete(Future<void> Function() delete) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await confirmDestructive(
      context,
      title: l10n.messageTemplateDeleteTitle(widget.template!.name),
      body: l10n.messageTemplateDeleteBody(widget.uses),
      action: l10n.messageTemplateDelete,
    );
    if (confirmed && mounted) await _run(delete);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    final labels = placeholderLabels(l10n);
    final failure = _failure;
    final delete = widget.onDelete;
    final name = _name.text.trim();
    final body = _body!.text.trim();
    final canSave = !_saving && name.isNotEmpty && body.isNotEmpty;

    return LoomiaDialog(
      title: widget.template == null
          ? l10n.messageTemplateNew
          : l10n.messageTemplateEdit,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          onPressed: canSave
              ? () => _run(() => widget.onSave(name, toStored(body, labels)))
              : null,
          child: _saving
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(material.saveButtonLabel),
        ),
      ],
      footer: delete == null
          ? null
          : TextButton(
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: _saving ? null : () => _delete(delete),
              child: Text(l10n.messageTemplateDelete),
            ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.ms,
        children: [
          if (failure != null) FormError(peopleFailureCopy(l10n, failure)),
          LabeledField(
            label: l10n.messageTemplateName,
            child: TextField(
              controller: _name,
              autofocus: widget.template == null,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
            ),
          ),
          LabeledField(
            label: l10n.messageTemplateBody,
            child: TextField(
              controller: _body,
              minLines: 4,
              maxLines: 10,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
            ),
          ),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final placeholder in MessagePlaceholder.values)
                ActionChip(
                  label: Text(l10n.messageTemplateInsert(labels[placeholder]!)),
                  onPressed: _saving
                      ? null
                      : () => _insert(labels[placeholder]!),
                ),
            ],
          ),
          Text(
            l10n.messageTemplateHint,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
