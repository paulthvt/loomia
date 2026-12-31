import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:loomia/app/router/routes.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/core/repeat/repeat_fields.dart';
import 'package:loomia/core/ui/form_error.dart';
import 'package:loomia/core/ui/labeled_field.dart';
import 'package:loomia/core/ui/loomia_dialog.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/core/ui/scope_dialog.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/calendar/data/follow_up_repository.dart';
import 'package:loomia/features/calendar/domain/sent_follow_up.dart';
import 'package:loomia/features/calendar/presentation/follow_ups_controller.dart';
import 'package:loomia/features/calendar/presentation/people_picker.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/presentation/people_controller.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/features/contacts/presentation/reminder_sheet.dart';
import 'package:loomia/features/notifications/data/push.dart';
import 'package:loomia/features/notifications/presentation/notifications_controller.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/tasks/presentation/tasks_controller.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Create or edit a task: a sheet on mobile, a dialog elsewhere. Closes once
/// saved or deleted. Returns the saved task; null when cancelled or deleted.
Future<Task?> showTask(
  BuildContext context, {
  required DateTime day,
  Task? editing,
  String? eventId,
  Teammate? teammate,
  Person? about,
}) => LoomiaDialog.show<Task>(
  context,
  (_) => _TaskForm(
    day: day,
    editing: editing,
    eventId: eventId,
    teammate: teammate,
    about: about,
  ),
);

/// The event's attendee, connected and getting tasks (#574): a follow-up
/// can go to them instead.
typedef Teammate = ({String personId, String name});

class _TaskForm extends ConsumerStatefulWidget {
  const _TaskForm({
    required this.day,
    this.editing,
    this.eventId,
    this.teammate,
    this.about,
  });

  /// The day this task is being created for; ignored when editing.
  final DateTime day;

  /// Null when adding.
  final Task? editing;

  /// The event a new task follows up (#574); ignored when editing.
  final String? eventId;

  /// Set with [eventId] when adding: For me / For them.
  final Teammate? teammate;

  /// Who a new task is about to start with (#607): the contact it is added
  /// from, or the person of a one-person event.
  final Person? about;

  @override
  ConsumerState<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends ConsumerState<_TaskForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.editing?.title);
  late final _note = TextEditingController(text: widget.editing?.note);
  late DateTime _day = widget.editing?.dueOn ?? widget.day;
  bool _saving = false;
  PeopleFailure? _failure;

  // For the teammate (#574): what and when only, sent to their account.
  bool _forTeammate = false;

  /// Who it is about (#607); null: no one.
  late String? _aboutId = widget.editing?.personId ?? widget.about?.id;
  String? _sendFailed;
  Teammate? get _teammate =>
      widget.editing == null && widget.eventId != null ? widget.teammate : null;

  // A time (#377): its push needs this phone's permission. Null allowed:
  // not asked yet, or no push here (the web).
  late TaskTime? _time = widget.editing?.dueTime;
  bool? _allowed;

  // The bell (#389): whether the time pushes. Kept when the time changes.
  late bool _alert = widget.editing?.alert ?? true;

  @override
  void initState() {
    super.initState();
    if (_time != null) unawaited(_checkAllowed());
  }

  Future<void> _checkAllowed() async {
    final allowed = await ref.read(pushProvider).allowed();
    if (mounted) setState(() => _allowed = allowed);
  }

  Future<void> _pickTime() async {
    final now = clock.now();
    final initial = switch (_time) {
      final time? => TimeOfDay(hour: time.hour, minute: time.minute),
      // The next full hour.
      null => TimeOfDay(hour: (now.hour + 1) % 24, minute: 0),
    };
    final picked = await pickTime(context, initial: initial);
    if (picked == null || !mounted) return;
    setState(() {
      // A time added (not changed) starts with the bell on.
      if (_time == null) _alert = true;
      _time = (hour: picked.hour, minute: picked.minute);
    });
    unawaited(_checkAllowed());
  }

  /// The first time on a task: the push needs a zone and the phone's yes.
  Future<void> _armPushes() async {
    final owner = ref.read(accountProvider)?.email;
    final zone = await ref.read(deviceTimeZoneProvider.future) ?? 'UTC';
    await ref
        .read(notificationSettingsProvider(owner).notifier)
        .ensureFor(zone);
  }

  // The repeat fields (#376). A done task keeps its rule unseen: no fields.
  late final Repeat? _old = widget.editing?.repeat;
  late bool _repeatOn = _old != null;
  late final _every = TextEditingController(text: '${_old?.every ?? 1}');
  late RepeatUnit _unit = _old?.unit ?? RepeatUnit.week;
  late DateTime? _until = _old?.until;

  bool get _showsRepeat => !(widget.editing?.done ?? false);

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    _every.dispose();
    super.dispose();
  }

  int get _everyValue => int.tryParse(_every.text) ?? 1;

  /// The rule as the fields read, counted from [day].
  Repeat _ruleFrom(DateTime day) => (
    every: _everyValue,
    unit: _unit,
    from: day,
    until: _until,
    scheduledOn: day,
  );

  /// What Save writes as the repeat (spec: Saving an edit). A done task
  /// keeps its rule unseen. Null result: cancelled.
  Future<(Repeat?,)?> _repeatToSave() async {
    final editing = widget.editing;
    if (editing != null && editing.done) return (_old,);
    return repeatToSave(
      context,
      on: _repeatOn,
      old: _old,
      oldDay: editing?.dueOn,
      day: _day,
      ruleFrom: _ruleFrom,
      wording: ScopeWording.task,
    );
  }

  Future<void> _write(
    Future<Task?> Function(TasksController tasks) write,
  ) async {
    final tasks = ref.read(
      tasksProvider(ref.read(accountProvider)?.email).notifier,
    );
    setState(() {
      _saving = true;
      _failure = null;
    });
    try {
      final saved = await write(tasks);
      if (mounted) Navigator.pop(context, saved);
    } on PeopleFailure catch (failure) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failure = failure;
        });
      }
    }
  }

  /// Sends the follow-up into the teammate's tasks; nothing is kept here
  /// but the event's record of it.
  Future<void> _send(Teammate teammate) async {
    if (!_form.currentState!.validate()) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final eventId = widget.eventId!;
    setState(() {
      _saving = true;
      _failure = null;
      _sendFailed = null;
    });
    try {
      await ref
          .read(followUpRepositoryProvider)
          .send(
            eventId: eventId,
            personId: teammate.personId,
            title: _title.text,
            dueOn: _day,
          );
      ref.invalidate(sentFollowUpsProvider(eventId));
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.followUpSent(teammate.name))),
      );
    } on SendFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (failure == SendFailure.refused) {
          _sendFailed = l10n.followUpSendFailed(teammate.name);
        } else {
          _failure = PeopleFailure.network;
        }
      });
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final editing = widget.editing;
    final title = _title.text.trim();
    final noteText = _note.text.trim();
    final note = noteText.isEmpty ? null : noteText;
    final repeat = await _repeatToSave();
    if (repeat == null || !mounted) return;
    final draft = (
      title: title,
      note: note,
      dueOn: _day,
      dueTime: _time,
      alert: _alert,
      repeat: repeat.$1,
    );
    // Starts notifying (a time added, or the bell back on): the push needs
    // the settings row and the phone's yes.
    final notifies = _time != null && _alert;
    final notified = editing?.dueTime != null && (editing?.alert ?? false);
    final arms = notifies && !notified;
    await _write((tasks) async {
      if (arms) await _armPushes();
      final saved = await (editing == null
          ? tasks.add(draft, eventId: widget.eventId, personId: _aboutId)
          : tasks.save(editing.id, draft, about: (personId: _aboutId)));
      // The OS prompt, once the task is safe; no answer is a failure.
      if (arms && _allowed != true) await ref.read(pushProvider).ask();
      return saved;
    });
  }

  /// Who it is about: a person from the book, or no one.
  Widget _aboutField(AppLocalizations l10n) {
    final book =
        ref.watch(peopleProvider(ref.watch(accountProvider)?.email)).value ??
        const <Person>[];
    final name = _aboutId == null
        ? null
        : book.where((p) => p.id == _aboutId).firstOrNull?.name ??
              (widget.about?.id == _aboutId ? widget.about?.name : null);
    Future<void> pick() async {
      final person = await pickPerson(context, people: book);
      if (person != null && mounted) setState(() => _aboutId = person.id);
    }

    return LabeledField(
      label: l10n.taskAbout,
      child: InkWell(
        onTap: _saving ? null : () => unawaited(pick()),
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: InputDecorator(
          decoration: InputDecoration(
            suffixIcon: _aboutId == null
                ? const Icon(Icons.person_add_alt_rounded)
                : IconButton(
                    tooltip: l10n.taskAboutClear,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: _saving
                        ? null
                        : () => setState(() => _aboutId = null),
                  ),
          ),
          child: Text(
            name ?? l10n.taskAboutNobody,
            style: name == null
                ? Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(color: LoomiaColors.of(context).textMuted)
                : null,
          ),
        ),
      ),
    );
  }

  Widget _repeatFields() => RepeatFields(
    on: _repeatOn,
    onOn: _saving ? null : (on) => setState(() => _repeatOn = on),
    every: _every,
    onEvery: () => setState(() {}),
    unit: _unit,
    onUnit: (unit) => setState(() => _unit = unit),
    until: _until,
    onUntil: (until) => setState(() => _until = until),
    day: _day,
    lineFrom: _old?.from ?? _day,
  );

  /// Add a time, or the time with ✕ and the bell (#377, #389). Under it, the
  /// line saying why it won't push: task pushes off in Settings, else this
  /// phone refusing them.
  Widget _timeField(AppLocalizations l10n) {
    final time = _time;
    final theme = Theme.of(context);
    // Loading, or no settings row yet: on, the column's default.
    final tasksOff =
        ref
            .watch(
              notificationSettingsProvider(ref.watch(accountProvider)?.email),
            )
            .value
            ?.tasks ==
        false;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: LoomiaColors.of(context).textMuted,
    );
    void openSettings() {
      final router = GoRouter.of(context);
      Navigator.pop(context);
      router.push(Routes.settingsNotifications);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        if (time == null)
          ActionChip(
            avatar: const Icon(Icons.schedule_rounded),
            label: Text(l10n.taskAddTime),
            onPressed: _saving ? null : () => unawaited(_pickTime()),
          )
        else
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.xs,
            children: [
              InputChip(
                avatar: const Icon(Icons.schedule_rounded),
                label: Text(_formatTime(time)),
                onPressed: _saving ? null : () => unawaited(_pickTime()),
                onDeleted: _saving ? null : () => setState(() => _time = null),
                deleteButtonTooltipMessage: l10n.taskRemoveTime,
              ),
              IconButton(
                isSelected: _alert,
                icon: const Icon(Icons.notifications_off_outlined),
                selectedIcon: const Icon(Icons.notifications_active_rounded),
                tooltip: _alert ? l10n.taskAlertOn : l10n.taskAlertOff,
                onPressed: tasksOff || _saving
                    ? null
                    : () => setState(() => _alert = !_alert),
              ),
            ],
          ),
        if (time != null && tasksOff)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(l10n.taskAlertsOff, style: muted),
              TextButton(
                onPressed: openSettings,
                child: Text(l10n.taskAlertsTurnOn),
              ),
            ],
          )
        else if (time != null && _allowed == false)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(l10n.taskNotificationsOff, style: muted),
              TextButton(
                onPressed: openSettings,
                child: Text(l10n.taskNotificationsSettings),
              ),
            ],
          ),
      ],
    );
  }

  /// "It was due at 14:00", or "Due at 14:00" when it's near, then In 15 min
  /// and In 1 hour.
  String _formatTime(TaskTime time) =>
      MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay(hour: time.hour, minute: time.minute),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    final editing = widget.editing;
    final failure = _failure;
    final teammate = _teammate;
    final sending = teammate != null && _forTeammate;

    return Form(
      key: _form,
      child: LoomiaDialog(
        title: editing == null ? l10n.taskNewTitle : l10n.taskEditTitle,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(material.cancelButtonLabel),
          ),
          FilledButton(
            onPressed: _saving
                ? null
                : () => unawaited(sending ? _send(teammate) : _save()),
            child: _saving
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    sending
                        ? l10n.followUpSend(teammate.name)
                        : material.saveButtonLabel,
                  ),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.ms,
          children: [
            if (failure != null) FormError(peopleFailureCopy(l10n, failure)),
            if (_sendFailed case final message?) FormError(message),
            if (teammate != null)
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, label: Text(l10n.followUpForMe)),
                  ButtonSegment(
                    value: true,
                    label: Text(l10n.followUpFor(teammate.name)),
                  ),
                ],
                selected: {_forTeammate},
                onSelectionChanged: _saving
                    ? null
                    : (selected) => setState(() {
                        _forTeammate = selected.single;
                        _sendFailed = null;
                      }),
              ),
            LabeledField(
              label: l10n.taskTitle,
              child: TextFormField(
                controller: _title,
                autofocus: editing == null,
                textCapitalization: TextCapitalization.sentences,
                validator: (value) => (value ?? '').trim().isEmpty
                    ? l10n.taskTitleRequired
                    : null,
              ),
            ),
            ReminderDayField(
              label: l10n.logWhen,
              value: _day,
              onChanged: (day) => setState(() {
                _day = day;
                // An end before the task's day ends nothing: drop it.
                if (_until case final until? when until.isBefore(day)) {
                  _until = null;
                }
              }),
            ),
            if (!sending) _aboutField(l10n),
            if (sending)
              Text(
                l10n.followUpForHint(teammate.name),
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: LoomiaColors.of(context).textMuted),
              ),
            if (!sending) _timeField(l10n),
            if (!sending && _showsRepeat) _repeatFields(),
            if (!sending)
              LabeledField(
                label: l10n.taskNote,
                child: TextFormField(
                  controller: _note,
                  minLines: 2,
                  maxLines: 6,
                  textCapitalization: TextCapitalization.sentences,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
