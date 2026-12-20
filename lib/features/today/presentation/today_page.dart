import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:loomia/app/router/routes.dart';
import 'package:loomia/app/shell/app_shell.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/business_model/business_model.dart';
import 'package:loomia/core/layout/breakpoints.dart';
import 'package:loomia/core/layout/content_columns.dart';
import 'package:loomia/core/repeat/repeat_fields.dart';
import 'package:loomia/core/ui/action_item.dart';
import 'package:loomia/core/ui/animated_rows.dart';
import 'package:loomia/core/ui/collapsing_hero.dart';
import 'package:loomia/core/ui/empty_state.dart';
import 'package:loomia/core/ui/fade_swap.dart';
import 'package:loomia/core/ui/hero_panel.dart';
import 'package:loomia/core/ui/load_failed.dart';
import 'package:loomia/core/ui/loomia_chip.dart';
import 'package:loomia/core/ui/loomia_top_bar.dart';
import 'package:loomia/core/ui/open_external.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/core/ui/section_header.dart';
import 'package:loomia/core/ui/slide_swap.dart';
import 'package:loomia/core/ui/status_bar_scrim.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/calendar/presentation/calendar_controller.dart';
import 'package:loomia/features/calendar/presentation/calendar_page.dart';
import 'package:loomia/features/calendar/presentation/event_page.dart';
import 'package:loomia/features/calendar/presentation/plan_sheet.dart';
import 'package:loomia/features/calendar/presentation/who_was_there_sheet.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/contacts/presentation/contacts_page.dart';
import 'package:loomia/features/contacts/presentation/log_activity_sheet.dart';
import 'package:loomia/features/contacts/presentation/next_step_section.dart';
import 'package:loomia/features/contacts/presentation/people_controller.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/features/contacts/presentation/undo_tick.dart';
import 'package:loomia/features/contacts/presentation/whats_next_sheet.dart';
import 'package:loomia/features/goals/domain/goal_rules.dart';
import 'package:loomia/features/goals/presentation/goal_line.dart';
import 'package:loomia/features/goals/presentation/goals_controller.dart';
import 'package:loomia/features/goals/presentation/ritual_card.dart';
import 'package:loomia/features/goals/presentation/volume_card.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:loomia/features/messages/presentation/message_sheet.dart';
import 'package:loomia/features/messages/presentation/message_templates_controller.dart';
import 'package:loomia/features/notifications/data/push.dart';
import 'package:loomia/features/notifications/domain/notification_settings.dart';
import 'package:loomia/features/notifications/presentation/notification_settings_form.dart';
import 'package:loomia/features/notifications/presentation/notifications_controller.dart';
import 'package:loomia/features/notifications/presentation/nudge_card.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/tasks/presentation/task_row.dart';
import 'package:loomia/features/tasks/presentation/tasks_controller.dart';
import 'package:loomia/features/tasks/presentation/toggle_task.dart';
import 'package:loomia/features/team/domain/check_in.dart';
import 'package:loomia/features/team/presentation/check_in_items.dart';
import 'package:loomia/features/today/domain/due.dart';
import 'package:loomia/features/today/domain/today_events.dart';
import 'package:loomia/features/today/presentation/action_origin.dart';
import 'package:loomia/features/today/presentation/all_done_card.dart';
import 'package:loomia/features/today/presentation/done_today.dart';
import 'package:loomia/features/today/presentation/today_event_items.dart';
import 'package:loomia/features/today/presentation/today_hero.dart';
import 'package:loomia/features/workflows/domain/event_workflow.dart';
import 'package:loomia/features/workflows/domain/progress.dart';
import 'package:loomia/features/workflows/presentation/event_workflows_controller.dart';
import 'package:loomia/features/workflows/presentation/workflows_controller.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// The home. Everything else in the product is support (design principle #1).
class TodayPage extends ConsumerStatefulWidget {
  const TodayPage({this.openTask, super.key});

  /// A task id from a tapped push (#377): its sheet opens once the tasks
  /// have loaded, if it is still open.
  final String? openTask;

  @override
  ConsumerState<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends ConsumerState<TodayPage> {
  /// Rows ([Due.key]) whose tick is in flight: their ring stays filled and
  /// takes no tap, so a second tap can't tick the next step too.
  final Set<String> _busy = {};

  /// The [TodayPage.openTask] already handled, so a rebuild doesn't open it
  /// twice.
  String? _opened;

  /// Opens [TodayPage.openTask]'s page when [tasks] holds it, then drops
  /// the parameter from the address.
  void _openFromPush(List<Task>? tasks) {
    final id = widget.openTask;
    // Cleared from the address: the same task's next push opens it again.
    if (id == null) _opened = null;
    if (id == null || id == _opened || tasks == null) return;
    _opened = id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.go(Routes.today);
      // Its page over Today (#390), ticked or not; a deleted one: Today.
      if (tasks.any((t) => t.id == id)) openTask(context, id);
    });
  }

  /// The time picked on the summary card; null shows the default, 19:00.
  TimeOfDay? _nudgeTime;

  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _onResume);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Back in the app, maybe on another day: what is due is worked out again
  /// from the device's today, and a stale book reloads, quietly, as on
  /// Contacts.
  void _onResume() {
    setState(() {});
    final owner = ref.read(accountProvider)?.email;
    final people = peopleProvider(owner);
    if (!ref.read(people.notifier).isStaleAt(DateTime.now())) return;
    ref.refresh(people.future).ignore();
    // With the book: a tick from another device takes its row off and
    // counts it, never one without the other.
    ref.invalidate(doneTodayProvider);
  }

  /// A task's ring: done today, with Undo. Not in the history, so not in
  /// [doneTodayProvider]: the hero counts it from the task list.
  Future<void> _tickTask(Task task) async {
    final key = task.key;
    if (!_busy.add(key)) return;
    setState(() {});
    try {
      await toggleTask(context, ref, task);
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _tick(Due due) async {
    final key = due.key;
    if (!_busy.add(key)) return;
    setState(() {});
    // A task about someone (#607) ticks as any task, its Undo included; the
    // history entry and the count follow the server's tick.
    if (due case DueTask(:final task)) {
      try {
        await toggleTask(context, ref, task);
        ref.invalidate(doneTodayProvider);
      } finally {
        if (mounted) setState(() => _busy.remove(key));
      }
      return;
    }
    final done = ref.read(
      doneTodayProvider((owner: ref.read(accountProvider)?.email, day: today()))
          .notifier,
    );
    final l10n = AppLocalizations.of(context);
    final owner = ref.read(accountProvider)?.email;
    final model =
        ref.read(accountProvider)?.businessModel ?? BusinessModel.other;
    final day = today();
    Person? after;
    try {
      final ticked = await writePeople(context, ref, (people) async {
        switch (due) {
          case DueStep(:final person, :final step):
            after = await people.completeStep(person, step, day);
          case DueTask():
            throw StateError('a task ticks as a task');
          // Its row has buttons instead of the ring: see _invite.
          case DueFollowUp():
            throw StateError('a follow-up has no ring');
          case DueNext():
            throw StateError('what comes next has no ring');
          case DueLoyalty(:final person, :final renewal):
            after = await people.checkLoyalty(
              person,
              renewal,
              day,
              loyaltyRenewsText(l10n, model, person, renewal),
            );
          case DueDate(:final person, :final date, :final occurrence):
            after = await people.checkDate(
              person,
              date,
              occurrence,
              day,
              dateReminderText(l10n, person, date, occurrence, day),
            );
        }
      });
      // The book dropped the row in this same microtask: the bar moves in
      // the frame the row starts to leave.
      if (!ticked || !mounted) return;
      done.add();
      final (message, undo) = switch (due) {
        DueStep(:final person, :final step) => (
          l10n.tickDoneFor(person.name, step.label),
          (PeopleController people) =>
              people.undoStep(person, after!, step, day),
        ),
        DueTask() => throw StateError('a task ticks as a task'),
        DueLoyalty(:final person, :final renewal) => (
          l10n.tickDoneLoyalty(person.name),
          (PeopleController people) =>
              people.undoLoyaltyCheck(person, after!, renewal),
        ),
        DueDate(:final person, :final date, :final occurrence) => (
          l10n.tickDoneDate(person.name),
          (PeopleController people) =>
              people.undoDateCheck(person, after!, date, occurrence),
        ),
        DueFollowUp() || DueNext() => throw StateError('not a tick'),
      };
      offerUndo(context, message, (container) async {
        await undo(container.read(peopleProvider(owner).notifier));
        container.invalidate(doneTodayProvider);
      });
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  /// Not now on Catch up: out of it for a month, with Undo (#481). False
  /// when the write failed, and said so.
  Future<bool> _notNow(List<Person> people) async {
    final l10n = AppLocalizations.of(context);
    final owner = ref.read(accountProvider)?.email;
    final ok = await writePeople(
      context,
      ref,
      (controller) => controller.dismissCatchUp(people, today()),
    );
    if (ok && mounted) {
      offerUndo(
        context,
        people.length == 1
            ? l10n.todayCatchUpPutOff(people.single.name)
            : l10n.todayCatchUpPutOffAll(people.length),
        (container) => container
            .read(peopleProvider(owner).notifier)
            .dismissCatchUp(people, null),
      );
    }
    return ok;
  }

  /// Going, Followed up or Remove on a follow-up row: the row leaves once
  /// the events reload; a failure keeps it and says so.
  Future<void> _invite(
    DueFollowUp due,
    Future<void> Function(EventsController events) write,
  ) async {
    final key = due.key;
    if (!_busy.add(key)) return;
    setState(() {});
    final events = ref.read(
      eventsProvider(ref.read(accountProvider)?.email).notifier,
    );
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      await write(events);
    } on PeopleFailure catch (failure) {
      messenger.showSnackBar(
        SnackBar(content: Text(peopleFailureCopy(l10n, failure))),
      );
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  /// Plan on an event step: the event, then the book reloads and the row
  /// leaves.
  Future<void> _planStep(DueStep due, EventWorkflow type) async {
    final key = due.key;
    if (!_busy.add(key)) return;
    setState(() {});
    try {
      await planEvent(context, due.person, type);
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  /// Later on an event step, a renewal, a date, what comes next or a
  /// follow-up (#607): back on the day picked.
  Future<void> _later(Due due) async {
    // A renewal or a date no later than its day: further would skip it.
    final day = await pickLater(
      context,
      last: switch (due) {
        DueLoyalty(:final renewal) => renewal,
        DueDate(:final occurrence) => occurrence,
        _ => null,
      },
    );
    if (day == null || !mounted) return;
    if (due is DueFollowUp) {
      return _invite(
        due,
        (events) => events.followUpLater(due.event.id, due.person.id, day),
      );
    }
    final key = due.key;
    if (!_busy.add(key)) return;
    setState(() {});
    try {
      await writePeople(
        context,
        ref,
        (people) => switch (due) {
          DueStep(:final person, :final step) => people.postponeStep(
            person,
            step,
            day,
          ),
          DueLoyalty(:final person) => people.laterLoyalty(person, day),
          DueDate(:final person, :final date) => people.laterDate(
            person,
            date,
            day,
          ),
          DueNext(:final person) => people.laterNext(person, day),
          DueTask() ||
          DueFollowUp() => throw StateError('no Later on Today for this'),
        },
      );
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _tickStep(DueEventStep due) async {
    final key = stepKey(due);
    if (!_busy.add(key)) return;
    setState(() {});
    final events = ref.read(
      eventsProvider(ref.read(accountProvider)?.email).notifier,
    );
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      await events.tick(due.event.id, due.step.id, today());
    } on PeopleFailure catch (failure) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(peopleFailureCopy(l10n, failure))),
        );
      return;
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
    if (!mounted) return;
    final owner = ref.read(accountProvider)?.email;
    // No history entry, not in the done count: the untick is all there is.
    offerUndo(
      context,
      l10n.tickDone(stepLabel(due.event, due.step)),
      (container) => container
          .read(eventsProvider(owner).notifier)
          .untick(due.event.id, due.step.id),
    );
  }

  /// The people, and this month's goals with them: a failed goals load has
  /// no Try again of its own on Today.
  Future<void> _refresh() {
    final owner = ref.read(accountProvider)?.email;
    ref.invalidate(goalsProvider(owner));
    ref.invalidate(eventsProvider(owner));
    ref.invalidate(tasksProvider(owner));
    ref.invalidate(doneTodayProvider);
    return refreshPeople(context, ref);
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(accountProvider);
    final owner = account?.email;
    final book = peopleProvider(owner);
    final lists = workflowsProvider(owner);
    final people = ref.watch(book);
    final workflows = ref.watch(lists);
    final tasks = ref.watch(tasksProvider(owner));
    _openFromPush(tasks.value);

    final calendarEvents = ref.watch(eventsProvider(owner));
    final eventWorkflows = ref.watch(eventWorkflowsProvider(owner));

    final now = DateTime.now();
    final day = today();
    final events = switch ((calendarEvents.value, eventWorkflows.value)) {
      (final list?, final flows) => todayEvents(list, flows ?? const [], now),
      _ => noTodayEvents,
    };

    return TodayView(
      eventsById: {
        for (final event in calendarEvents.value ?? const <CalendarEvent>[])
          event.id: event,
      },
      // `.value` survives a failed refresh, so the rows stay on screen.
      due: switch ((people.value, workflows.value)) {
        (final everyone?, final all?) => AsyncData(
          // A failed events load hides follow-ups, not the list.
          dueToday(
            everyone,
            all,
            today(),
            events: calendarEvents.value ?? const [],
            tasks: tasks.value ?? const [],
          ),
        ),
        _ when people.hasError => AsyncError(
          people.error!,
          people.stackTrace ?? StackTrace.empty,
        ),
        _ when workflows.hasError => AsyncError(
          workflows.error!,
          workflows.stackTrace ?? StackTrace.empty,
        ),
        _ => const AsyncLoading(),
      },
      // `.value` survives a failed refresh here too.
      // For me: tasks about no one; the others are under their person.
      tasks: switch (tasks.value) {
        final list? => AsyncData([
          for (final task in list)
            if (task.personId == null) task,
        ]),
        _ => tasks,
      },
      now: now,
      // Steps and reminders from the history, tasks from their list.
      done: switch (ref
          .watch(doneTodayProvider((owner: owner, day: day)))
          .value) {
        final ticked? =>
          ticked +
              (tasks.value ?? const <Task>[])
                  // About someone: counted with the history already.
                  .where((task) => task.doneOn == day && task.personId == null)
                  .length +
              // Event steps ticked today: not in the history either.
              [
                for (final event
                    in calendarEvents.value ?? const <CalendarEvent>[])
                  ...event.stepsDone.values,
              ].where((on) => on == day).length,
        null => null,
      },
      firstName: account?.firstName ?? '',
      // With a sidebar, Settings is its account block instead.
      accountAction: context.screenSize.usesSideNavigation
          ? HeroIconButton(
              onPressed: _refresh,
              tooltip: AppLocalizations.of(context).contactsRefresh,
              icon: Icons.refresh_rounded,
            )
          : const AccountButton(),
      busy: _busy,
      onTick: (due) => unawaited(_tick(due)),
      onGoing: (due) => unawaited(
        _invite(due, (events) => events.setGoing(due.event.id, due.person.id)),
      ),
      onFollowedUp: (due) => unawaited(
        _invite(
          due,
          (events) => events.followedUp(due.event.id, due.person.id, today()),
        ),
      ),
      onPlan: switch (eventWorkflows.value) {
        // Until the types load, there is nothing to plan.
        null => null,
        final types => (due) {
          if (findEventWorkflow(types, due.step.step.eventWorkflowId)
              case final type?) {
            unawaited(_planStep(due, type));
          }
        },
      },
      onLater: (due) => unawaited(_later(due)),
      templates: watchMessageTemplates(ref),
      onMessage: (due) => unawaited(
        showMessageSheet(
          context,
          due.person,
          templateId: due.step.step.messageTemplateId,
          step: true,
        ),
      ),
      onMessageDate: (due) => unawaited(showMessageSheet(context, due.person)),
      onNext: (due) => unawaited(
        showWhatsNext(
          context,
          due.person,
          due.workflow,
          workflows.value ?? const [],
        ),
      ),
      onRemoveInvite: (due) => unawaited(
        _invite(due, (events) => events.uninvite(due.event.id, due.person.id)),
      ),
      onOpen: (person) => openContact(context, person.id),
      onTickTask: (task) => unawaited(_tickTask(task)),
      onOpenTask: (task) => openTask(context, task.id),
      onRetry: () {
        if (people.hasError) ref.invalidate(book);
        if (workflows.hasError) ref.invalidate(lists);
        if (tasks.hasError) ref.invalidate(tasksProvider(owner));
      },
      onRefresh: _refresh,
      goals: ref.watch(goalsProvider(owner)).value,
      model: account?.businessModel ?? BusinessModel.other,
      onGoals: () => context.go(Routes.goals),
      onRitual: () => context.push(Routes.goalsClose),
      checkIns: checkIns([
        for (final person in people.value ?? const <Person>[])
          if (person.stage == Stage.team) person,
      ], today()),
      onCheckIn: (person) => unawaited(showLogActivity(context, person)),
      onNotNow: _notNow,
      events: events,
      onOpenEvent: (event) => openEvent(context, event.id),
      onMarkDone: (event) {
        if (people.value == null) {
          openEvent(context, event.id);
        } else {
          unawaited(
            showWhoWasThere(
              context,
              event: event,
              people: eventPeople(event, people.value!),
            ),
          );
        }
      },
      onTickStep: (due) => unawaited(_tickStep(due)),
      onEditEventStep: (due) =>
          unawaited(editEventStep(context, ref, due.event, due.step)),
      onEditStep: (due) => unawaited(
        editStep(
          context,
          ref,
          due.person,
          due.step,
          onOpen: () => openContact(context, due.person.id),
          openLabel: AppLocalizations.of(context)
              .stepActionOpenPerson(firstName(due.person)),
        ),
      ),
      onJoin: (link) => unawaited(openExternal(context, link)),
      nudge: _nudge(owner),
    );
  }

  /// Asked once, on a phone with push: no settings row yet. Either answer
  /// creates one, and the card goes.
  Widget? _nudge(String? owner) {
    if (owner == null || ref.watch(pushAvailableProvider).value != true) {
      return null;
    }
    final settings = ref.watch(notificationSettingsProvider(owner));
    if (settings case AsyncData(value: null)) {
      // ponytail: UTC when the zone can't be read; see the settings screen.
      final zone = ref.watch(deviceTimeZoneProvider).value ?? 'UTC';
      final time = _nudgeTime;
      final offer = time == null
          ? NotificationSettings(timeZone: zone)
          : NotificationSettings(
              timeZone: zone,
              hour: time.hour,
              minute: time.minute,
            );
      return NudgeCard(
        time: formatSummaryTime(context, offer),
        onPickTime: () => unawaited(_pickNudgeTime(offer)),
        onTurnOn: () => unawaited(_answerNudge(owner, offer, turnOn: true)),
        onNotNow: () => unawaited(_answerNudge(owner, offer, turnOn: false)),
      );
    }
    return null;
  }

  /// The card's time, from its picker; dismissed keeps the one shown.
  Future<void> _pickNudgeTime(NotificationSettings offer) async {
    final picked = await pickTime(
      context,
      initial: TimeOfDay(hour: offer.hour, minute: offer.minute),
    );
    if (picked != null && mounted) setState(() => _nudgeTime = picked);
  }

  /// Turn on asks the OS; a refusal saves it off, as Not now does.
  Future<void> _answerNudge(
    String owner,
    NotificationSettings offer, {
    required bool turnOn,
  }) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(notificationSettingsProvider(owner).notifier);
    final granted = turnOn && await ref.read(pushProvider).ask();
    try {
      await controller.save(offer.copyWith(enabled: granted));
    } on PeopleFailure catch (failure) {
      messenger.showSnackBar(
        SnackBar(content: Text(peopleFailureCopy(l10n, failure))),
      );
    }
  }
}

/// "Good morning, Pauline" from the device clock: morning before noon,
/// afternoon before 6 pm, evening after. Without a first name, no comma.
String greeting(AppLocalizations l10n, DateTime now, String firstName) {
  final part = now.hour < 12
      ? 'morning'
      : now.hour < 18
      ? 'afternoon'
      : 'evening';
  final name = firstName.trim();
  return name.isEmpty
      ? l10n.todayGreeting(part)
      : l10n.todayGreetingNamed(part, name);
}

/// The screen as a function of its inputs, so it can be previewed and tested
/// without providers. One column on every size.
class TodayView extends StatefulWidget {
  const TodayView({
    required this.due,
    required this.tasks,
    required this.now,
    required this.firstName,
    required this.onTick,
    required this.onOpen,
    required this.onRetry,
    required this.onRefresh,
    this.done,
    this.busy = const {},
    this.onGoing,
    this.onFollowedUp,
    this.onRemoveInvite,
    this.onPlan,
    this.onLater,
    this.templates = const [],
    this.onMessage,
    this.onMessageDate,
    this.onNext,
    this.onTickTask,
    this.onOpenTask,
    this.accountAction,
    this.goals,
    this.model = BusinessModel.other,
    this.onGoals,
    this.onRitual,
    this.checkIns = const [],
    this.onCheckIn,
    this.onNotNow,
    this.events = noTodayEvents,
    this.onOpenEvent,
    this.onMarkDone,
    this.onTickStep,
    this.onEditEventStep,
    this.onEditStep,
    this.onJoin,
    this.nudge,
    this.eventsById = const {},
    super.key,
  });

  final AsyncValue<List<Due>> due;

  /// The calendar's events by id: the one a task was written from (#607).
  final Map<String, CalendarEvent> eventsById;
  final AsyncValue<List<Task>> tasks;

  /// Steps, reminders and tasks ticked today; null while unknown or
  /// failed, and then the hero has no bar.
  final int? done;

  /// The device clock: the date, the greeting, and which steps are late.
  final DateTime now;

  /// Empty when the account has none: the greeting goes without.
  final String firstName;

  /// [Due.key]s whose tick is in flight.
  final Set<String> busy;

  final void Function(Due due) onTick;

  /// A follow-up row's buttons.
  final void Function(DueFollowUp due)? onGoing;
  final void Function(DueFollowUp due)? onFollowedUp;
  final void Function(DueFollowUp due)? onRemoveInvite;

  /// An event step's buttons (#315).
  final void Function(DueStep due)? onPlan;
  final void Function(Due due)? onLater;

  /// A step with one of these templates offers Message (#628).
  final List<MessageTemplate> templates;
  final void Function(DueStep due)? onMessage;

  /// A date's Message (#670): the sheet for the person, templates and all.
  final void Function(DueDate due)? onMessageDate;

  /// "What's next for Sophie?": opens the sheet (#316).
  final void Function(DueNext due)? onNext;
  final void Function(Person person) onOpen;

  /// Task callbacks.
  final void Function(Task task)? onTickTask;
  final void Function(Task task)? onOpenTask;

  final VoidCallback onRetry;
  final Future<void> Function() onRefresh;

  /// Top-bar entry to Settings, where there is no sidebar to hold it.
  final Widget? accountAction;

  /// This month's goals; null while loading or failed, and then Today shows
  /// nothing of them.
  final GoalsMonth? goals;

  /// For the goal line's unit.
  final BusinessModel model;

  /// The goal line's tap: opens Goals.
  final VoidCallback? onGoals;

  /// The close-and-plan card's Start: opens /goals/close.
  final VoidCallback? onRitual;

  /// Team members to catch up with: folded under the day on a phone or
  /// tablet, in the side column on desktop.
  final List<CheckIn> checkIns;

  /// A check-in row's button: opens Log something.
  final void Function(Person person)? onCheckIn;

  /// Not now on Catch up, for one row or the folded line's everyone; true
  /// when it went through.
  final Future<bool> Function(List<Person> people)? onNotNow;

  /// Today's events, events to mark, and steps due.
  final TodayEvents events;

  /// An event's title: opens the event.
  final void Function(CalendarEvent event)? onOpenEvent;

  /// "How did … go?" → Mark who was there.
  final void Function(CalendarEvent event)? onMarkDone;

  /// A step's ring: marks it done.
  final void Function(DueEventStep step)? onTickStep;

  /// A checklist step's row, past its ring: its sheet (#607).
  final void Function(DueEventStep step)? onEditEventStep;

  /// A plain workflow step's row: its sheet (#607); null opens the person.
  final void Function(DueStep due)? onEditStep;

  /// Join: opens the link.
  final void Function(Uri link)? onJoin;

  /// The daily summary's offer, below People and Tasks, until it is answered.
  final Widget? nudge;

  @override
  State<TodayView> createState() => _TodayViewState();
}

class _TodayViewState extends State<TodayView> {
  /// Per `docs/design/responsive-design.md`: the priority column's width.
  static const double _column = 624;

  /// Desktop: the hero card beside the greeting.
  static const double _heroCardWidth = 440;

  /// "And N more waiting" was tapped. Resets on leaving Today.
  bool _expanded = false;

  /// Show or Hide on Catch up; null follows [_catchUpShown]'s default.
  /// Resets on leaving Today.
  bool? _catchUpOpen;

  /// Catch up unfolded: as last tapped, else only when nothing is due, so
  /// the day's list keeps the screen (#342).
  bool get _catchUpShown =>
      _catchUpOpen ??
      switch (widget.due) {
        AsyncData(:final value) => value.isEmpty,
        _ => false,
      };

  /// The priority rows as last built, by person; a null due is a row on its
  /// way out.
  List<({String id, Due? due})> _slots = const [];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final desktop = context.screenSize.isDesktop;
    final day = DateTime(widget.now.year, widget.now.month, widget.now.day);
    final goals = widget.goals;
    final ritual = goals == null ? null : pendingRitual(day, goals.plans);
    final goalLine = desktop || goals == null || !hasGoalLine(goals)
        ? null
        : GoalLine(
            month: goals,
            today: day,
            model: widget.model,
            onTap: widget.onGoals ?? () {},
          );
    // Phone: first under the hero. Desktop: in the side column.
    final ritualCard = [
      if (!desktop && ritual != null) ...[
        ritualInvitation(ritual, widget.onRitual ?? () {}),
        const SizedBox(height: AppSpacing.lg),
      ],
    ];
    // Desktop: open, no Show / Hide. Beside the list, or leading it once
    // everything is done (#518).
    final catchUp = checkInItems(
      l10n,
      widget.checkIns,
      onOpen: widget.onOpen,
      onCheckIn: widget.onCheckIn ?? (_) {},
      onNotNow: widget.onNotNow ?? (_) async => false,
    );

    final eventItems = todayEventItems(
      context,
      events: widget.events,
      now: widget.now,
      onOpen: widget.onOpenEvent ?? (_) {},
      onMarkDone: widget.onMarkDone ?? (_) {},
      onTick: widget.onTickStep ?? (_) {},
      onEditStep: widget.onEditEventStep,
      onJoin: widget.onJoin ?? (_) {},
      busySteps: widget.busy,
    );
    // As a whole: the last row out takes its header with it, fading, so its
    // check is still seen.
    final eventsBlock = [
      FadeSwap(
        duration: AppMotion.slow,
        child: eventItems.isEmpty
            ? const SizedBox.shrink(key: ValueKey('no-events'))
            : Column(
                key: const ValueKey('events'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...eventItems,
                  SizedBox(height: desktop ? AppSpacing.xl : AppSpacing.lg),
                ],
              ),
      ),
    ];

    // Until they load, or when they fail, no task counts.
    final tasks = switch (widget.tasks) {
      AsyncData(:final value) => todayTasks(value, day),
      _ => const <Task>[],
    };
    final tasksBlock = _tasks(l10n, tasks, day);
    final loading = [
      ...ritualCard,
      ...eventsBlock,
      const Center(child: CircularProgressIndicator()),
    ];

    final (branch, rows) = switch (widget.due) {
      // Tasks still on their way: no "up to date", no people-only headline.
      AsyncData() when !widget.tasks.hasValue && !widget.tasks.hasError => (
        'loading',
        loading,
      ),
      // Event steps are on the day's list too (#572): none left either.
      AsyncData(:final value)
          when value.isEmpty &&
              tasks.isEmpty &&
              widget.events.steps.isEmpty &&
              (widget.done ?? 0) > 0 =>
        (
          'done',
          // No empty Tasks header (#518). Desktop: what is left worth doing
          // leads; a phone has Catch up after the list already.
          desktop
              ? [...eventsBlock, ...catchUp]
              : [...ritualCard, ...eventsBlock],
        ),
      AsyncData(:final value) when value.isEmpty && tasks.isEmpty => (
        'up-to-date',
        [
          ...ritualCard,
          ...eventsBlock,
          const _UpToDate(),
          SizedBox(height: desktop ? AppSpacing.xl : AppSpacing.lg),
          // No empty Tasks header (#568), only the retry when they failed.
          // Nothing to slide out here: a tick lands on 'done'.
          if (widget.tasks.hasError) ...tasksBlock,
        ],
      ),
      AsyncData(:final value) => (
        'due',
        _due(l10n, value, desktop, ritualCard, eventsBlock, tasksBlock),
      ),
      AsyncError(:final error) => (
        'error',
        [
          ...ritualCard,
          ...eventsBlock,
          LoadFailed(
            offline: error == PeopleFailure.network,
            title: l10n.todayLoadFailed,
            onRetry: widget.onRetry,
          ),
        ],
      ),
      _ => ('loading', loading),
    };
    final allDone = branch == 'done';
    // Desktop: the month and the team beside the priority list.
    final side = [
      if (goals != null && hasGoalLine(goals))
        volumeCard(
          context,
          month: goals,
          today: day,
          model: widget.model,
          onTap: widget.onGoals,
        ),
      if (ritual != null) ritualInvitation(ritual, widget.onRitual ?? () {}),
      // One group: its rows keep their own 12px rhythm. Once all is done it
      // leads the main column instead.
      if (catchUp.isNotEmpty && !allDone)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: catchUp,
        ),
    ];
    // The last row ticked away: the done state is under it as its list fades,
    // and the row's check finishes drawing on the way out.
    final listed = [
      FadeSwap(
        duration: AppMotion.slow,
        child: Column(
          key: ValueKey(branch),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        ),
      ),
    ];

    final nudge = widget.nudge;
    final content = [
      ...listed,
      FadeSwap(
        duration: AppMotion.quick,
        child: nudge == null
            ? const SizedBox.shrink(key: ValueKey('no-nudge'))
            : Padding(
                key: const ValueKey('nudge'),
                padding: const EdgeInsets.only(top: AppSpacing.lg),
                child: nudge,
              ),
      ),
    ];

    // The white card on the gradient: what is left, or the all-done moment.
    // On desktop the band itself carries the moment.
    final Widget? card = switch ((branch, widget.due)) {
      ('done', _) when desktop => null,
      ('done', _) => AllDoneCard(
        done: widget.done!,
        firstName: widget.firstName,
      ),
      ('due', AsyncData(:final value)) => _hero(l10n, value, tasks),
      _ => null,
    };
    final heroCard = card == null
        ? null
        : FadeSwap(
            key: const ValueKey('hero-card'),
            duration: AppMotion.slow,
            // Heard apart from the greeting.
            child: Semantics(
              key: ValueKey(branch),
              container: true,
              child: HeroCard(child: card),
            ),
          );
    final topBar = Semantics(
      container: true,
      child: LoomiaTopBar(
        eyebrow: l10n.todayDate(widget.now),
        title: greeting(l10n, widget.now, widget.firstName),
        large: desktop,
        action: widget.accountAction,
        gap: 0,
        onHero: true,
      ),
    );
    final bottom = MediaQuery.paddingOf(context).bottom;

    final Widget list;
    if (desktop) {
      list = ListView(
        // Pull to refresh works on a short list too.
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xxl,
          vertical: AppSpacing.xl,
        ).add(EdgeInsets.only(bottom: bottom)),
        children: [
          HeroPanel(
            shape: HeroShape.band,
            padding: const EdgeInsets.all(AppSpacing.xl),
            children: [
              // The greeting is in both layouts, so it never dims.
              FadeSwap(
                duration: AppMotion.slow,
                child: allDone
                    ? KeyedSubtree(
                        key: const ValueKey('band-done'),
                        child: AllDoneBand(
                          header: topBar,
                          done: widget.done!,
                          firstName: widget.firstName,
                        ),
                      )
                    : Row(
                        key: const ValueKey('band'),
                        children: [
                          Expanded(child: topBar),
                          if (heroCard != null) ...[
                            const SizedBox(width: AppSpacing.lg),
                            SizedBox(width: _heroCardWidth, child: heroCard),
                          ],
                        ],
                      ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          ContentColumns(
            main: content,
            side: [
              for (final (index, piece) in side.indexed) ...[
                if (index > 0) const SizedBox(height: AppSpacing.md),
                piece,
              ],
            ],
          ),
        ],
      );
    } else {
      // From the screen's top edge, under the status bar.
      final belowTop = [
        ?goalLine,
        if (goalLine != null && heroCard != null)
          const SizedBox(height: AppSpacing.md),
        ?heroCard,
      ];
      // One list child each, so each is heard on its own.
      final pieces = [
        for (final piece in [
          ...content,
          // Desktop has them in the side column.
          if (widget.checkIns.isNotEmpty) ...[
            // Once all is done, what is above (the hero, the ritual, the
            // events) already ends with this gap; a nudge doesn't.
            if (!allDone || nudge != null)
              const SizedBox(height: AppSpacing.lg),
            ...checkInItems(
              l10n,
              widget.checkIns,
              onOpen: widget.onOpen,
              onCheckIn: widget.onCheckIn ?? (_) {},
              onNotNow: widget.onNotNow ?? (_) async => false,
              collapsed: !_catchUpShown,
              onToggle: () => setState(() => _catchUpOpen = !_catchUpShown),
            ),
          ],
        ])
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: piece,
          ),
      ];
      // The list runs under the floating bar, padded by its room.
      final padding = EdgeInsets.only(bottom: AppSpacing.md + bottom);
      // All done keeps its full bar too: what is left is empty.
      final progress = switch ((branch, widget.due)) {
        ('due' || 'done', AsyncData(:final value)) => _progress(value, tasks),
        _ => null,
      };
      // Phone and tablet share one tree, the hero collapsing on a phone
      // only: a rotation keeps the list's state (#666). The greeting, the
      // goal and the card shrink to a compact bar that keeps today's
      // progress on screen (#649).
      list = CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          CollapsingHero(
            collapses: context.screenSize.isMobile,
            expanded: topBar,
            collapsed: CollapsedHeroBar(
              title: l10n.todayTitle,
              subtitle: l10n.todayDate(widget.now),
              progress: switch (progress) {
                (:final done, :final total) => (
                  value: total == 0 ? 0.0 : done / total,
                  label: l10n.todayDone(done, total),
                ),
                null => null,
              },
              account: widget.accountAction,
            ),
            below: belowTop.isEmpty
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: belowTop,
                  ),
            belowGap: goalLine != null ? AppSpacing.xs : AppSpacing.md,
            body: SliverPadding(
              padding: padding.add(const EdgeInsets.only(top: AppSpacing.lg)),
              sliver: SliverList.list(children: pieces),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      body: SafeArea(
        // A phone's hero paints under the status bar and pads itself.
        top: desktop,
        bottom: false,
        child: Align(
          alignment: AlignmentDirectional.topStart,
          child: ConstrainedBox(
            // Desktop: ContentColumns caps and centres the two columns.
            constraints: BoxConstraints(
              maxWidth: desktop ? double.infinity : _column,
            ),
            // The status bar's frost, for a tablet's list; a phone's collapsed
            // hero covers the status bar itself.
            child: StatusBarScrim(
              child: NotificationListener<Notification>(
                onNotification: context.screenSize.isMobile
                    ? StatusBarScrim.hidesScroll
                    : (_) => false,
                child: RefreshIndicator(
                  onRefresh: widget.onRefresh,
                  edgeOffset: desktop ? 0 : MediaQuery.paddingOf(context).top,
                  child: list,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The Tasks header and today's open tasks under it; a failed load in
  /// their place. Nothing while they load.
  List<Widget> _tasks(AppLocalizations l10n, List<Task> tasks, DateTime day) =>
      switch (widget.tasks) {
        AsyncData() => [
          SectionHeader(title: l10n.todaySectionTasks),
          // Slots that outlive their task, so a ticked one waits for its
          // check and slides out instead of vanishing.
          AnimatedRows(
            spacing: AppSpacing.ms,
            slideOut: true,
            children: [
              for (final task in tasks)
                ActionItem(
                  key: ValueKey(task.key),
                  name: task.title,
                  reason: task.note,
                  detail: taskOrigin(l10n, task, widget.eventsById, day),
                  icon: Icons.assignment_outlined,
                  tag: repeatIcon(context, task),
                  maxLines: 2,
                  chip: task.dueOn.isBefore(day)
                      ? DateChip(dueLabel(l10n, task.dueOn, day))
                      : timeChip(context, task),
                  onOpen: switch (widget.onOpenTask) {
                    final open? => () => open(task),
                    null => null,
                  },
                  onResolve: switch (widget.onTickTask) {
                    final tick? => () => tick(task),
                    null => null,
                  },
                  resolved: widget.busy.contains(task.key),
                  resolveLabel: l10n.nextStepMarkDone(task.title),
                ),
            ],
          ),
        ],
        AsyncError(:final error) => [
          SectionHeader(title: l10n.todaySectionTasks),
          LoadFailed(
            offline: error == PeopleFailure.network,
            title: l10n.todayTasksLoadFailed,
            onRetry: widget.onRetry,
          ),
        ],
        _ => const [],
      };

  /// What is left today, on the hero card.
  /// Rows ticked today out of today's list; null while unknown. Rows, not
  /// people: each tick moves the bar.
  ({int done, int total})? _progress(List<Due> due, List<Task> tasks) {
    final done = widget.done;
    return done == null
        ? null
        : (
            done: done,
            total:
                done + widget.events.steps.length + due.length + tasks.length,
          );
  }

  Widget _hero(AppLocalizations l10n, List<Due> due, List<Task> tasks) {
    // People, not rows: a step and a reminder are one person to message.
    final people = {for (final row in due) row.person.id}.length;
    // The event checklist steps due: in the sentence and the bar (#572).
    final reminders = widget.events.steps.length;
    return TodayHero(
      eyebrow: l10n.todayTitle,
      headline: switch ((reminders, people, tasks.length)) {
        (0, _, 0) => l10n.todayHeadline(people),
        (0, 0, final count) => l10n.todayHeadlineTasks(count),
        (0, _, final count) => l10n.todayHeadlineBoth(people, count),
        // The hero shows only with people or tasks due.
        (_, _, 0) => l10n.todayHeadlineRemindersPeople(reminders, people),
        (_, 0, final count) => l10n.todayHeadlineRemindersTasks(
          reminders,
          count,
        ),
        (_, _, final count) => l10n.todayHeadlineAll(reminders, people, count),
      },
      progress: _progress(due, tasks),
    );
  }

  List<Widget> _due(
    AppLocalizations l10n,
    List<Due> due,
    bool desktop,
    List<Widget> ritualCard,
    List<Widget> eventsBlock,
    List<Widget> tasksBlock,
  ) {
    final shown = _expanded ? due : due.take(desktop ? 6 : 5).toList();
    final now = widget.now;
    final day = DateTime(now.year, now.month, now.day);
    return [
      ...ritualCard,
      ...eventsBlock,
      if (due.isNotEmpty) ...[
        SectionHeader(title: l10n.todaySectionPeople),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _slotted(shown, (due) => _row(l10n, due, day)),
        ),
        if (shown.length < due.length) ...[
          const SizedBox(height: AppSpacing.ms),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => setState(() => _expanded = true),
              child: Text(l10n.todayShowMore(due.length - shown.length)),
            ),
          ),
        ],
        SizedBox(height: desktop ? AppSpacing.xl : AppSpacing.lg),
      ],
      ...tasksBlock,
    ];
  }

  /// One slot per person, so a ticked row slides out where it was and the
  /// next step slides in over it. A person who left keeps an empty slot at
  /// their place, after whoever was above them, while it closes.
  // ponytail: the empty slots stay until Today is rebuilt from scratch, one
  // per row ticked away during a visit; prune them on a timer if that grows.
  List<Widget> _slotted(List<Due> shown, Widget Function(Due due) row) {
    final next = <({String id, Due? due})>[
      for (final due in shown) (id: due.key, due: due),
    ];
    final live = {for (final slot in next) slot.id};
    for (final (index, slot) in _slots.indexed) {
      if (live.contains(slot.id)) continue;
      var at = 0;
      for (var above = index - 1; above >= 0; above--) {
        final found = next.indexWhere((other) => other.id == _slots[above].id);
        if (found != -1) {
          at = found + 1;
          break;
        }
      }
      next.insert(at, (id: slot.id, due: null));
    }
    _slots = next;

    var gap = false;
    final slots = <Widget>[];
    for (final slot in next) {
      final due = slot.due;
      slots.add(
        SlideSwap(
          key: ValueKey(slot.id),
          // The gap belongs to the row below it, and only once a row is
          // above: when the first row leaves, the next one's gap closes too.
          padding: EdgeInsets.only(top: gap ? AppSpacing.ms : 0),
          child: due == null ? null : row(due),
        ),
      );
      if (due != null) gap = true;
    }
    return slots;
  }

  /// Done with a workflow: the row opens what comes next. No ring, no date:
  /// nothing about it is late.
  Widget _whatsNext(AppLocalizations l10n, DueNext due) {
    final open = widget.onNext;
    return ActionItem(
      key: ValueKey(due.key),
      name: due.person.name,
      photoPath: due.person.photoPath,
      reason: l10n.nextWhatTitle(firstName(due.person)),
      detail: l10n.nextWhatDone(due.workflow.name),
      tag: LoomiaChip(label: stageLabel(l10n, due.person.stage)),
      onOpen: open == null ? null : () => open(due),
      actions: [_laterButton(l10n, due)],
    );
  }

  /// A contact's date (#670): the chip says it all; Message, Mark as done
  /// and Later on one line under the whole card.
  Widget _date(AppLocalizations l10n, DueDate due, DateTime day) {
    final busy = widget.busy.contains(due.key);
    final message = widget.onMessageDate;
    final later = widget.onLater;
    return ActionItem(
      key: ValueKey(due.key),
      name: due.person.name,
      photoPath: due.person.photoPath,
      tag: LoomiaChip(label: stageLabel(l10n, due.person.stage)),
      chip: DateChip(dateDueLabel(l10n, due.date, due.occurrence, day)),
      onOpen: () => widget.onOpen(due.person),
      footer: Row(
        children: [
          // Too narrow for both, Mark as done goes under Message; Later
          // keeps the end.
          Expanded(
            // The text button's own padding is the gap.
            child: Wrap(
              runSpacing: AppSpacing.xs,
              children: [
                messageButton(
                  context,
                  onPressed: busy || message == null
                      ? null
                      : () => message(due),
                ),
                TextButton(
                  onPressed: busy ? null : () => widget.onTick(due),
                  child: Text(l10n.actionMarkAsDone),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: l10n.nextStepLater,
            visualDensity: VisualDensity.compact,
            onPressed: busy || later == null ? null : () => later(due),
            icon: const Icon(Icons.schedule_rounded),
          ),
        ],
      ),
    );
  }

  /// Later: a day picked, then the row leaves until it.
  Widget _laterButton(AppLocalizations l10n, Due due) {
    final later = widget.onLater;
    return TextButton(
      onPressed: widget.busy.contains(due.key) || later == null
          ? null
          : () => later(due),
      child: Text(l10n.nextStepLater),
    );
  }

  /// Someone not going yet: Going, Followed up, Remove instead of the ring.
  Widget _followUp(AppLocalizations l10n, DueFollowUp due, DateTime day) {
    final busy = widget.busy.contains(due.key);
    void Function()? on(void Function(DueFollowUp)? action) =>
        busy || action == null ? null : () => action(due);
    return ActionItem(
      key: ValueKey(due.key),
      name: due.person.name,
      photoPath: due.person.photoPath,
      reason: dueReason(l10n, widget.model, due),
      tag: LoomiaChip(label: stageLabel(l10n, due.person.stage)),
      chip: due.day.isBefore(day)
          ? DateChip(dueLabel(l10n, due.day, day))
          : null,
      onOpen: () => widget.onOpen(due.person),
      actions: [
        FilledButton.tonal(
          style: AppTheme.tonal(context),
          onPressed: on(widget.onGoing),
          child: Text(l10n.eventGoing),
        ),
        TextButton(
          onPressed: on(widget.onFollowedUp),
          child: Text(l10n.eventFollowedUp),
        ),
        TextButton(
          onPressed: on(widget.onRemoveInvite),
          child: Text(l10n.todayRemoveInvite),
        ),
        _laterButton(l10n, due),
      ],
    );
  }

  Widget _row(AppLocalizations l10n, Due due, DateTime day) {
    if (due is DueFollowUp) return _followUp(l10n, due, day);
    if (due is DueNext) return _whatsNext(l10n, due);
    if (due is DueDate) return _date(l10n, due, day);
    // A new step or reminder is a new card: it slides in.
    final reason = dueReason(l10n, widget.model, due);
    final (key, detail) = switch (due) {
      DueStep(:final step, missed: final event?) => (
        step.step.id,
        l10n.nextStepMissed(event.title, event.startsAt.toLocal()),
      ),
      DueStep(:final step) => (
        step.step.id,
        l10n.nextStepProgress(step.workflow.name, step.index, step.total),
      ),
      // What she wrote needs no label (#607): only how it repeats.
      DueTask(:final task) => (
        task.key,
        taskOrigin(l10n, task, widget.eventsById, day) ??
            switch (task.repeat) {
              final repeat? => repeatRuleLine(l10n, repeat),
              null => null,
            },
      ),
      DueFollowUp() => throw StateError('built by _followUp'),
      DueNext() => throw StateError('built by _whatsNext'),
      DueDate() => throw StateError('built by _date'),
      DueLoyalty() => (due.key, null),
    };
    return ActionItem(
      key: ValueKey(key),
      name: due.person.name,
      photoPath: due.person.photoPath,
      reason: reason,
      detail: detail,
      // The workflow's own icon, so its line never reads as the step (#572).
      detailIcon: due is DueStep && due.missed == null
          ? Icons.route_rounded
          : null,
      tag: LoomiaChip(label: stageLabel(l10n, due.person.stage)),
      // The accent chip only when a real date drives it: late. A renewal is
      // never late: it is asked until its day.
      chip: due is! DueLoyalty && due.day.isBefore(day)
          ? DateChip(dueLabel(l10n, due.day, day))
          : null,
      onOpen: switch ((due, widget.onOpenTask, widget.onEditStep)) {
        (DueTask(:final task), final open?, _) => () => open(task),
        // An event step keeps Plan and Later, and opens the person.
        (final DueStep step, _, final edit?) when !step.step.isEvent =>
          () => edit(step),
        _ => () => widget.onOpen(due.person),
      },
      onResolve: () => widget.onTick(due),
      resolved: widget.busy.contains(due.key),
      resolveLabel: l10n.nextStepMarkDone(reason),
      actions: switch (due) {
        DueStep(:final step) when step.isEvent => _plan(due),
        DueStep() when _message(due) != null => [
          messageButton(context, onPressed: _message(due)),
          TextButton(
            onPressed: widget.busy.contains(due.key)
                ? null
                : () => widget.onTick(due),
            child: Text(l10n.actionMarkAsDone),
          ),
        ],
        // Buttons replace the ring, so the tick is one of them.
        DueLoyalty() => [
          FilledButton.tonal(
            style: AppTheme.tonal(context),
            onPressed: widget.busy.contains(due.key)
                ? null
                : () => widget.onTick(due),
            child: Text(l10n.actionMarkAsDone),
          ),
          _laterButton(l10n, due),
        ],
        _ => null,
      },
    );
  }

  /// Plan and Later instead of the ring; disabled while busy.
  List<Widget> _plan(DueStep due) {
    final busy = widget.busy.contains(due.key);
    void Function()? on(void Function(DueStep)? action) =>
        busy || action == null ? null : () => action(due);
    final buttons = planButtons(
      context,
      onPlan: on(widget.onPlan),
      onLater: on(widget.onLater),
    );
    if (_message(due) case final message?) {
      buttons.insert(
        1,
        messageButton(context, onPressed: busy ? null : message),
      );
    }
    return buttons;
  }

  /// Opens the Message sheet on [due]'s template; null when it has none.
  VoidCallback? _message(DueStep due) {
    final message = widget.onMessage;
    if (message == null ||
        findTemplate(widget.templates, due.step.step.messageTemplateId) ==
            null) {
      return null;
    }
    return () => message(due);
  }
}

class _UpToDate extends StatelessWidget {
  const _UpToDate();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return EmptyState(
      icon: Icons.wb_twilight_rounded,
      title: l10n.todayEmptyTitle,
      body: l10n.todayEmptyBody,
    );
  }
}

/// What [due] asks, in plain words: the row's reason on Today and in the
/// Calendar (#378).
String dueReason(AppLocalizations l10n, BusinessModel model, Due due) =>
    switch (due) {
      DueStep(:final step) => step.label,
      DueTask(:final task) => task.title,
      DueLoyalty(:final person, :final renewal) => loyaltyRenewsText(
        l10n,
        model,
        person,
        renewal,
      ),
      DueFollowUp(:final person, :final event) => l10n.todayFollowUp(
        firstName(person),
        event.title,
        event.startsAt.toLocal(),
      ),
      DueNext(:final person) => l10n.nextWhatTitle(firstName(person)),
      // Today's alone: the Calendar shows the date itself.
      DueDate(:final person, :final date, :final occurrence) =>
        dateReminderText(l10n, person, date, occurrence, today()),
    };

/// "Julie's LRP renews Oct 15": the Today row, and the history entry its
/// tick writes.
String loyaltyRenewsText(
  AppLocalizations l10n,
  BusinessModel model,
  Person person,
  DateTime renewal,
) => l10n.todayLoyaltyRenews(
  firstName(person),
  l10n.loyaltyLabel(model.name),
  renewal,
);

/// "Birthday in 2 days · turns 41": a date's chip on Today (#670).
String dateDueLabel(
  AppLocalizations l10n,
  PersonDate date,
  DateTime occurrence,
  DateTime today,
) => dateWithYears(
  l10n,
  date,
  occurrence,
  l10n.todayDateDue(dateName(l10n, date), daysBetween(today, occurrence)),
);

/// "Marie: Birthday in 2 days · turns 41": the history entry marking a
/// date done on Today writes (#670).
String dateReminderText(
  AppLocalizations l10n,
  Person person,
  PersonDate date,
  DateTime occurrence,
  DateTime today,
) => l10n.todayDateReminder(
  firstName(person),
  dateDueLabel(l10n, date, occurrence, today),
);
