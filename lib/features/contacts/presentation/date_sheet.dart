import 'package:flutter/services.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/core/ui/labeled_field.dart';
import 'package:loomia/core/ui/loomia_dialog.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// How the date sheet closed: saved, or deleted (editing only).
sealed class DateSheetResult {
  const DateSheetResult();
}

final class DateSaved extends DateSheetResult {
  const DateSaved(this.draft);

  final PersonDateDraft draft;
}

final class DateDeleted extends DateSheetResult {
  const DateDeleted();
}

/// Adds a date to a contact, or edits [editing] (#670). A sheet on mobile, a
/// dialog elsewhere; null when cancelled. The caller writes what comes back.
Future<DateSheetResult?> showDateSheet(
  BuildContext context, {
  PersonDate? editing,
}) => LoomiaDialog.show<DateSheetResult>(
  context,
  (_) => DateForm(editing: editing),
);

class DateForm extends StatefulWidget {
  const DateForm({this.editing, super.key});

  final PersonDate? editing;

  @override
  State<DateForm> createState() => _DateFormState();
}

class _DateFormState extends State<DateForm> {
  /// A leap year, so 29 February can be picked when no year is given.
  static const int _anyYear = 2000;

  late DateKind _kind = widget.editing?.kind ?? DateKind.birthday;
  late final _label = TextEditingController(text: widget.editing?.label);
  late final _year = TextEditingController(
    text: widget.editing?.year?.toString(),
  );
  late int _month = widget.editing?.month ?? today().month;
  late int _day = widget.editing?.day ?? today().day;
  late int? _remindAhead = widget.editing == null
      ? defaultRemindAhead
      : widget.editing!.remindAhead;

  @override
  void dispose() {
    _label.dispose();
    _year.dispose();
    super.dispose();
  }

  int? get _yearValue => int.tryParse(_year.text);

  /// The year typed, or a leap year when there is none (or it is invalid).
  int get _shownYear => _yearInvalid ? _anyYear : _yearValue ?? _anyYear;

  /// Typed but not a year from 1900 to this one: "19", "1850", next year.
  bool get _yearInvalid => switch (_yearValue) {
    null => _year.text.isNotEmpty,
    final year => year < 1900 || year > today().year,
  };
  bool get _canSave =>
      !_yearInvalid &&
      (_kind == DateKind.birthday || _label.text.trim().isNotEmpty);

  /// Opens on the year typed, or 30 years back; the year picked is typed in.
  Future<void> _pickYear() async {
    final year = await pickYear(
      context,
      initial: _yearInvalid
          ? today().year - 30
          : _yearValue ?? today().year - 30,
      first: 1900,
      last: today().year,
    );
    if (year != null && mounted) setState(() => _year.text = '$year');
  }

  /// Within the year typed, so its weekdays are right and a day it didn't
  /// have can't be picked; within a leap year otherwise.
  Future<void> _pickDay() async {
    final year = _shownYear;
    final day = await pickDay(
      context,
      initial: occurrenceIn(_draftDate, year),
      first: DateTime(year),
      last: DateTime(year, 12, 31),
    );
    if (day != null && mounted) {
      setState(() {
        _month = day.month;
        _day = day.day;
      });
    }
  }

  /// The day and month as picked, for the domain's helpers.
  PersonDate get _draftDate =>
      PersonDate(id: '', kind: _kind, month: _month, day: _day, updatedAt: '');

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await confirmDestructive(
      context,
      title: l10n.dateDeleteTitle,
      action: l10n.dateDeleteConfirm,
    );
    if (confirmed && mounted) Navigator.pop(context, const DateDeleted());
  }

  void _save() => Navigator.pop(
    context,
    DateSaved((
      kind: _kind,
      label: _kind == DateKind.custom ? _label.text.trim() : null,
      month: _month,
      // 29 February in a year that had none is the 28th, shown and saved.
      day: occurrenceIn(_draftDate, _shownYear).day,
      year: _yearValue,
      remindAhead: _remindAhead,
    )),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);

    Widget chips<T>(
      List<(T, String)> options,
      T value,
      ValueChanged<T> onPick,
    ) => Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final (option, label) in options)
          ChoiceChip(
            label: Text(label),
            selected: option == value,
            onSelected: (_) => setState(() => onPick(option)),
          ),
      ],
    );

    return LoomiaDialog(
      title: widget.editing == null ? l10n.dateAdd : l10n.dateEditTitle,
      titleAction: widget.editing == null
          ? null
          : DeleteAction(tooltip: l10n.dateDelete, onPressed: _delete),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          onPressed: _canSave ? _save : null,
          child: Text(material.saveButtonLabel),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.ms,
        children: [
          chips(
            [
              (DateKind.birthday, l10n.dateBirthday),
              (DateKind.custom, l10n.dateOther),
            ],
            _kind,
            (kind) => _kind = kind,
          ),
          if (_kind == DateKind.custom)
            LabeledField(
              label: l10n.dateLabel,
              child: TextField(
                controller: _label,
                autofocus: widget.editing == null,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(hintText: l10n.dateLabelHint),
              ),
            ),
          LabeledField(
            label: l10n.dateDay,
            child: Semantics(
              button: true,
              child: InkWell(
                onTap: _pickDay,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    suffixIcon: Icon(Icons.calendar_today_outlined),
                  ),
                  child: Text(
                    l10n.dateDayValue(occurrenceIn(_draftDate, _shownYear)),
                  ),
                ),
              ),
            ),
          ),
          LabeledField(
            label: l10n.dateYear,
            child: TextField(
              controller: _year,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(4),
              ],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                errorText: _yearInvalid ? l10n.dateYearInvalid : null,
                suffixIcon: IconButton(
                  onPressed: _pickYear,
                  tooltip: l10n.dateYearPick,
                  icon: const Icon(Icons.calendar_month_outlined),
                ),
              ),
            ),
          ),
          LabeledField(
            label: l10n.dateReminder,
            child: chips(
              [
                for (final days in remindAheadChoices)
                  (days, remindAheadLabel(l10n, days)),
              ],
              _remindAhead,
              (days) => _remindAhead = days,
            ),
          ),
        ],
      ),
    );
  }
}
