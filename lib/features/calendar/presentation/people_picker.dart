import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/contact_row.dart';
import 'package:loomia/core/ui/loomia_dialog.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/search_key.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/features/contacts/presentation/stage_filter.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// People to invite: [people] (the book, sorted by name) without [except],
/// searchable and filtered by stage, several at once. A sheet on mobile, a
/// dialog elsewhere.
/// Resolves to the ids picked, or null when dismissed.
Future<Set<String>?> pickPeople(
  BuildContext context, {
  required List<Person> people,
  Set<String> except = const {},
}) => LoomiaDialog.show<Set<String>>(
  context,
  (_) => _PeoplePicker(
    people: [
      for (final person in people)
        if (!except.contains(person.id)) person,
    ],
  ),
);

/// One person from [people] (#607): who an action is about. Resolves to
/// them, or null when dismissed.
Future<Person?> pickPerson(
  BuildContext context, {
  required List<Person> people,
}) async {
  final picked = await LoomiaDialog.show<Set<String>>(
    context,
    (_) => _PeoplePicker(people: people, single: true),
  );
  final id = picked?.singleOrNull;
  return id == null ? null : people.where((p) => p.id == id).firstOrNull;
}

class _PeoplePicker extends StatefulWidget {
  const _PeoplePicker({required this.people, this.single = false});

  final List<Person> people;

  /// One tap picks and closes.
  final bool single;

  @override
  State<_PeoplePicker> createState() => _PeoplePickerState();
}

class _PeoplePickerState extends State<_PeoplePicker> {
  final Set<String> _picked = {};
  String _query = '';

  /// The stage chips on; none is everyone.
  Set<Stage> _stages = const {};

  void _toggle(String id) {
    if (widget.single) {
      Navigator.pop(context, {id});
      return;
    }
    setState(() {
      if (!_picked.remove(id)) _picked.add(id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final query = searchKey(_query);
    // ponytail: builds every row, inside the dialog's scroll view; a lazy
    // list if a book of thousands makes the sheet slow to open.
    // Who is picked stays picked when filtered out.
    final shown = [
      for (final person in widget.people)
        if (StageFilter.shows(_stages, person) &&
            searchKey(person.name).contains(query))
          person,
    ];

    return LoomiaDialog(
      title: widget.single ? l10n.taskAboutPickTitle : l10n.peoplePickerTitle,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        if (!widget.single)
          FilledButton(
            onPressed: _picked.isEmpty
                ? null
                : () => Navigator.pop(context, {..._picked}),
            child: Text(l10n.peoplePickerAdd(_picked.length)),
          ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          TextField(
            textInputAction: TextInputAction.search,
            decoration: AppTheme.search(context).copyWith(
              hintText: l10n.peoplePickerSearch,
              prefixIcon: const Icon(Icons.search_rounded),
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
          StageFilter(
            value: _stages,
            onChanged: (stages) => setState(() => _stages = stages),
          ),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(
                l10n.peoplePickerNobody,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: LoomiaColors.of(context).textMuted),
              ),
            )
          else
            for (final person in shown)
              ContactRow(
                name: person.name,
                photoPath: person.photoPath,
                subtitle: stageLabel(l10n, person.stage),
                checked: widget.single ? null : _picked.contains(person.id),
                onTap: () => _toggle(person.id),
              ),
        ],
      ),
    );
  }
}
