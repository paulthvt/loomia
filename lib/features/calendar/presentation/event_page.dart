import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:loomia/app/router/back.dart';
import 'package:loomia/app/router/routes.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/layout/breakpoints.dart';
import 'package:loomia/core/ui/contact_row.dart';
import 'package:loomia/core/ui/empty_state.dart';
import 'package:loomia/core/ui/hero_panel.dart';
import 'package:loomia/core/ui/load_failed.dart';
import 'package:loomia/core/ui/loomia_card.dart';
import 'package:loomia/core/ui/loomia_dialog.dart';
import 'package:loomia/core/ui/open_external.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/core/ui/scope_dialog.dart';
import 'package:loomia/core/ui/section_header.dart';
import 'package:loomia/core/ui/status_bar_scrim.dart';
import 'package:loomia/core/ui/tick_ring.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/calendar/data/event_repository.dart';
import 'package:loomia/features/calendar/data/follow_up_repository.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/calendar/domain/event_report.dart';
import 'package:loomia/features/calendar/domain/sent_follow_up.dart';
import 'package:loomia/features/calendar/presentation/calendar_controller.dart';
import 'package:loomia/features/calendar/presentation/calendar_page.dart';
import 'package:loomia/features/calendar/presentation/event_form.dart';
import 'package:loomia/features/calendar/presentation/event_row.dart';
import 'package:loomia/features/calendar/presentation/follow_ups_block.dart';
import 'package:loomia/features/calendar/presentation/follow_ups_controller.dart';
import 'package:loomia/features/calendar/presentation/people_picker.dart';
import 'package:loomia/features/calendar/presentation/report_editor.dart';
import 'package:loomia/features/calendar/presentation/report_view.dart';
import 'package:loomia/features/calendar/presentation/who_was_there_sheet.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/search_key.dart';
import 'package:loomia/features/contacts/presentation/contacts_page.dart';
import 'package:loomia/features/contacts/presentation/people_controller.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/features/sharing/domain/share_item.dart';
import 'package:loomia/features/sharing/domain/shared_goals.dart';
import 'package:loomia/features/sharing/presentation/contact_sharing_controller.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/tasks/presentation/task_sheet.dart';
import 'package:loomia/features/tasks/presentation/tasks_controller.dart';
import 'package:loomia/features/tasks/presentation/toggle_task.dart';
import 'package:loomia/features/workflows/domain/event_workflow.dart';
import 'package:loomia/features/workflows/presentation/event_step_copy.dart';
import 'package:loomia/features/workflows/presentation/event_workflows_controller.dart';
import 'package:loomia/features/workflows/presentation/step_action_sheet.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// An invited contact found in the book.
typedef EventPerson = ({Person person, Attendee attendee});

/// [event]'s attendees found in [book], by name. Someone deleted from the
/// contacts on another device is left out rather than shown nameless.
List<EventPerson> eventPeople(CalendarEvent event, List<Person> book) {
  final byId = {for (final person in book) person.id: person};
  return [
    for (final attendee in event.attendees)
      if (byId[attendee.personId] case final person?)
        (person: person, attendee: attendee),
  ]..sort(
    (a, b) => searchKey(a.person.name).compareTo(searchKey(b.person.name)),
  );
}

/// The last done event of the type with the person, before the day, that
/// has a report: what was said on the previous call. Null when none.
final previousReportProvider = FutureProvider.autoDispose
    .family<
      CalendarEvent?,
      ({String eventWorkflowId, String personId, DateTime before})
    >(
      (ref, key) => ref
          .watch(eventRepositoryProvider)
          .previousReport(
            eventWorkflowId: key.eventWorkflowId,
            personId: key.personId,
            before: key.before,
          ),
      retry: (error, _) => null,
    );

/// [shared] when its items include tasks: the follow-up sheet offers to
/// send to them, by their first name, else the contact's.
Teammate? _teammate(
  SharedGoals? shared,
  String personId,
  List<EventPerson> people,
) {
  if (shared == null || !shared.items.contains(ShareItem.tasks)) return null;
  final contact = people
      .where((p) => p.person.id == personId)
      .firstOrNull
      ?.person
      .name;
  final name = shared.memberFirstName.isEmpty
      ? (contact ?? '')
      : shared.memberFirstName;
  return name.isEmpty ? null : (personId: personId, name: name);
}

/// Removes the record only; their task stays.
Future<void> _removeSent(
  BuildContext context,
  WidgetRef ref,
  SentFollowUp item,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  try {
    await ref.read(followUpRepositoryProvider).remove(item.id);
  } on PeopleFailure catch (failure) {
    messenger.showSnackBar(
      SnackBar(content: Text(peopleFailureCopy(l10n, failure))),
    );
  }
  ref.invalidate(sentFollowUpsProvider(item.eventId));
}

/// One event on mobile and tablet: a screen of its own above the month.
class EventPage extends StatelessWidget {
  const EventPage({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    // The hero holds back and runs under the status bar.
    return Scaffold(
      body: SafeArea(
        top: false,
        child: StatusBarScrim(child: EventPane(id: id)),
      ),
    );
  }
}

/// An event found in the loaded calendar (there is no second fetch), wired
/// to editing, deleting and the other apps. Shared by [EventPage] and the
/// desktop pane.
/// [step]'s sheet on [event] (#607): renamed, put off or skipped, on this
/// event only. Its type's own title and day are stored as none.
Future<void> editEventStep(
  BuildContext context,
  WidgetRef ref,
  CalendarEvent event,
  EventWorkflowStep step, {
  bool onItsPage = false,
}) {
  final l10n = AppLocalizations.of(context);
  final events = ref.read(
    eventsProvider(ref.read(accountProvider)?.email).notifier,
  );
  final day = event.day;
  final typeDay = DateTime(day.year, day.month, day.day + step.days);
  return showStepAction(
    context,
    title: stepLabel(event, step),
    due: stepDue(event, step),
    origin: event.title,
    onlyFor: l10n.stepActionOnlyThisEvent,
    skipConfirm: l10n.stepActionSkipForEvent,
    onSave: (title, due) => events.setStepOverride(
      event.id,
      step.id,
      dueOn: due == typeDay ? null : due,
      label: title == step.label ? null : title,
    ),
    onSkip: () => events.setStepOverride(event.id, step.id, skipped: true),
    // From Today, the event is one tap away, as the row used to open it.
    onOpenPerson: onItsPage ? null : () => openEvent(context, event.id),
    openLabel: l10n.stepActionOpenEvent,
  );
}

class EventPane extends ConsumerWidget {
  const EventPane({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = eventsProvider(ref.watch(accountProvider)?.email);
    final events = ref.watch(provider);
    final list = events.value;
    if (list == null) {
      return events.hasError
          ? LoadFailed(
              offline: events.error == PeopleFailure.network,
              title: l10n.calendarLoadFailed,
              onRetry: () => ref.invalidate(provider),
            )
          : const Center(child: CircularProgressIndicator());
    }
    final event = list.where((event) => event.id == id).firstOrNull;
    if (event == null) {
      return Center(
        child: EmptyState(
          icon: Icons.event_busy_outlined,
          title: l10n.eventNotFound,
          body: l10n.eventNotFoundBody,
        ),
      );
    }
    final book = ref.watch(peopleProvider(ref.watch(accountProvider)?.email));
    final bookPeople = book.value;
    if (bookPeople == null) {
      return book.hasError
          ? LoadFailed(
              offline: book.error == PeopleFailure.network,
              title: l10n.contactsLoadError,
              onRetry: () => ref.invalidate(
                peopleProvider(ref.read(accountProvider)?.email),
              ),
            )
          : const Center(child: CircularProgressIndicator());
    }
    final people = eventPeople(event, bookPeople);
    final owner = ref.watch(accountProvider)?.email;
    final eventWorkflows =
        ref.watch(eventWorkflowsProvider(owner)).value ??
        const <EventWorkflow>[];
    final type = findEventWorkflow(eventWorkflows, event.eventWorkflowId);
    final steps = [
      for (final step in type?.steps ?? const <EventWorkflowStep>[])
        if (!stepSkipped(event, step)) step,
    ];
    final report = reportFor(event, type);
    final attendee = event.attendees.singleOrNull;
    final previous = type == null || report.isEmpty || attendee == null
        ? null
        : ref
              .watch(
                previousReportProvider((
                  eventWorkflowId: type.id,
                  personId: attendee.personId,
                  before: event.startsAt,
                )),
              )
              .value;
    final tasks = ref.watch(tasksProvider(owner)).value ?? const <Task>[];
    // The one attendee, when connected and getting tasks (#574).
    final teammate = report.isEmpty || attendee == null
        ? null
        : _teammate(
            ref.watch(contactSharingProvider(attendee.personId)).value?.shared,
            attendee.personId,
            people,
          );
    final sent =
        ref.watch(sentFollowUpsProvider(event.id)).value ??
        const <SentFollowUp>[];
    final previousSent = previous == null
        ? const <SentFollowUp>[]
        : ref.watch(sentFollowUpsProvider(previous.id)).value ??
              const <SentFollowUp>[];
    return EventView(
      report: report,
      previousReport: previous,
      followUps: followUpsOf(tasks, event.id),
      previousFollowUps: previous == null
          ? const []
          : followUpsOf(tasks, previous.id),
      onAddFollowUp: () => unawaited(
        showTask(
          context,
          day: followUpDay(event.day, today()),
          eventId: event.id,
          teammate: teammate,
          // A one-person event: the to-do is about her (#607).
          about: event.attendees.length == 1
              ? people
                    .where(
                      (p) => p.person.id == event.attendees.single.personId,
                    )
                    .firstOrNull
                    ?.person
              : null,
        ),
      ),
      sent: sent,
      previousSent: previousSent,
      onRemoveSent: (item) => unawaited(_removeSent(context, ref, item)),
      onOpenTask: (task) =>
          unawaited(showTask(context, day: task.dueOn, editing: task)),
      onToggleTask: (task) => unawaited(toggleTask(context, ref, task)),
      event: event,
      people: people,
      now: DateTime.now(),
      onAddPeople: () => unawaited(_invite(context, ref, event)),
      onRemove: (person) => unawaited(_uninvite(context, ref, event, person)),
      onGoing: (person) => unawaited(
        _write(context, ref, (events) => events.setGoing(event.id, person.id)),
      ),
      onFollowedUp: (person) => unawaited(
        _write(
          context,
          ref,
          (events) => events.followedUp(event.id, person.id, today()),
        ),
      ),
      onOpenPerson: (person) => openContact(context, person.id),
      onMarkDone: () =>
          unawaited(showWhoWasThere(context, event: event, people: people)),
      onEdit: () => unawaited(_edit(context, ref, event)),
      onDelete: () => unawaited(_delete(context, ref, event)),
      onOpenPlace: (place) => unawaited(
        openExternal(
          context,
          mapsUri(
            place,
            apple: !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS,
          ),
        ),
      ),
      onJoin: (link) => unawaited(openExternal(context, link)),
      steps: steps,
      onTick: (step, done) => unawaited(_tick(context, ref, event, step, done)),
      onEditStep: (step) =>
          unawaited(editEventStep(context, ref, event, step, onItsPage: true)),
    );
  }

  Future<void> _invite(
    BuildContext context,
    WidgetRef ref,
    CalendarEvent event,
  ) async {
    final owner = ref.read(accountProvider)?.email;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final people = ref.read(peopleProvider(owner)).value ?? const [];
    final events = ref.read(eventsProvider(owner).notifier);
    final picked = await pickPeople(
      context,
      people: people,
      except: {for (final attendee in event.attendees) attendee.personId},
    );
    if (!context.mounted) return;
    if (picked == null || picked.isEmpty) return;
    final following = await _following(context, event);
    if (following == null) return;
    try {
      await events.invite(event.id, picked, today(), following: following);
    } on PeopleFailure catch (failure) {
      messenger.showSnackBar(
        SnackBar(content: Text(peopleFailureCopy(l10n, failure))),
      );
    }
  }

  Future<void> _uninvite(
    BuildContext context,
    WidgetRef ref,
    CalendarEvent event,
    Person person,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final events = ref.read(
      eventsProvider(ref.read(accountProvider)?.email).notifier,
    );
    final following = await _following(context, event);
    if (following == null) return;
    try {
      await events.uninvite(event.id, person.id, following: following);
    } on PeopleFailure catch (failure) {
      messenger.showSnackBar(
        SnackBar(content: Text(peopleFailureCopy(l10n, failure))),
      );
    }
  }

  /// On an occurrence, whether a change on its people reaches the following
  /// ones: false on a single event, null when cancelled.
  Future<bool?> _following(BuildContext context, CalendarEvent event) async {
    if (event.series == null) return false;
    final scope = await pickScope(context);
    if (scope == null || !context.mounted) return null;
    return scope == EventScope.following;
  }

  Future<void> _write(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function(EventsController events) write,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final events = ref.read(
      eventsProvider(ref.read(accountProvider)?.email).notifier,
    );
    try {
      await write(events);
    } on PeopleFailure catch (failure) {
      messenger.showSnackBar(
        SnackBar(content: Text(peopleFailureCopy(l10n, failure))),
      );
    }
  }

  Future<void> _tick(
    BuildContext context,
    WidgetRef ref,
    CalendarEvent event,
    EventWorkflowStep step,
    bool done,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final events = ref.read(
      eventsProvider(ref.read(accountProvider)?.email).notifier,
    );
    try {
      if (done) {
        await events.tick(event.id, step.id, today());
      } else {
        await events.untick(event.id, step.id);
      }
    } on PeopleFailure catch (failure) {
      messenger.showSnackBar(
        SnackBar(content: Text(peopleFailureCopy(l10n, failure))),
      );
    }
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    CalendarEvent event,
  ) async {
    final book =
        ref.read(peopleProvider(ref.read(accountProvider)?.email)).value ??
        const [];
    final saved = await showEventForm(
      context,
      event: event,
      people: [for (final p in eventPeople(event, book)) p.person],
    );
    if (saved != null && context.mounted) {
      ref.read(calendarSelectionProvider.notifier).select(saved.day);
    }
  }

  /// Leaves the event first, so its screen never shows it missing.
  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    CalendarEvent event,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final events = ref.read(
      eventsProvider(ref.read(accountProvider)?.email).notifier,
    );
    final bool following;
    if (event.series != null && !event.done) {
      final loaded = ref.read(eventsProvider(ref.read(accountProvider)?.email));
      final scope = await pickScope(
        context,
        delete: true,
        losesReport: {
          if (event.report != null) EventScope.one,
          if (reportsFrom(loaded.value ?? const [], event))
            EventScope.following,
        },
      );
      if (scope == null || !context.mounted) return;
      following = scope == EventScope.following;
    } else {
      final confirmed = await confirmDestructive(
        context,
        title: l10n.eventDeleteTitle(event.title),
        body: event.report == null
            ? l10n.eventDeleteBody
            : l10n.eventDeleteReportBody,
        action: l10n.eventDeleteAction,
      );
      if (!confirmed || !context.mounted) return;
      following = false;
    }
    if (context.screenSize.isDesktop) {
      context.go(Routes.calendar);
    } else {
      final leaving = ModalRoute.of(context);
      backOr(context, Routes.calendar);
      await leaving?.completed;
    }
    try {
      await (following ? events.endSeries(event.id) : events.remove(event.id));
    } on PeopleFailure catch (failure) {
      messenger.showSnackBar(
        SnackBar(content: Text(peopleFailureCopy(l10n, failure))),
      );
    }
  }
}

/// The event as a function of its inputs, for previews and tests.
class EventView extends StatelessWidget {
  const EventView({
    required this.event,
    required this.people,
    required this.now,
    required this.onAddPeople,
    required this.onRemove,
    required this.onGoing,
    required this.onFollowedUp,
    required this.onOpenPerson,
    required this.onMarkDone,
    required this.onEdit,
    required this.onDelete,
    required this.onOpenPlace,
    required this.onJoin,
    required this.steps,
    required this.onTick,
    this.onEditStep,
    this.report = const [],
    this.previousReport,
    this.followUps = const [],
    this.previousFollowUps = const [],
    this.sent = const [],
    this.previousSent = const [],
    this.onRemoveSent,
    this.onAddFollowUp,
    this.onOpenTask,
    this.onToggleTask,
    super.key,
  });

  final CalendarEvent event;
  final List<EventPerson> people;
  final DateTime now;
  final VoidCallback onAddPeople;
  final void Function(Person) onRemove;

  /// Someone invited said they are coming.
  final void Function(Person) onGoing;

  /// Someone invited was just followed up: the next follow-up counts from
  /// today.
  final void Function(Person) onFollowedUp;
  final void Function(Person) onOpenPerson;
  final VoidCallback onMarkDone;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  /// Opens the maps app on the place.
  final void Function(String place) onOpenPlace;
  final void Function(Uri link) onJoin;
  final List<EventWorkflowStep> steps;
  final void Function(EventWorkflowStep step, bool done) onTick;

  /// A step's row, past its ring: its sheet (#607).
  final void Function(EventWorkflowStep step)? onEditStep;

  /// Its fields, from `reportFor`: none outside a one-person type with a
  /// report, and then the notes read as prep notes.
  final List<ReportEntry> report;

  /// The last call's report with the same person, from
  /// [previousReportProvider].
  final CalendarEvent? previousReport;

  /// This event's follow-ups (#574), from `followUpsOf`. Shown under the
  /// report, and kept in view when its type no longer has one.
  final List<Task> followUps;

  /// [previousReport]'s follow-ups, read in its sheet.
  final List<Task> previousFollowUps;

  /// Sent to the connected attendee (#574), here and on [previousReport].
  final List<SentFollowUp> sent;
  final List<SentFollowUp> previousSent;
  final void Function(SentFollowUp)? onRemoveSent;
  final VoidCallback? onAddFollowUp;
  final void Function(Task)? onOpenTask;
  final void Function(Task)? onToggleTask;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final place = event.place;
    final link = event.link;
    final notes = event.notes;

    final colors = LoomiaColors.of(context);
    final desktop = context.screenSize.isDesktop;
    final hero = DetailHero(
      band: desktop,
      onBack: desktop ? null : () => backOr(context, Routes.calendar),
      title: event.title,
      editTooltip: l10n.eventEdit,
      onEdit: onEdit,
      deleteTooltip: l10n.eventDelete,
      onDelete: onDelete,
      lines: [
        HeroLine(
          icon: const Icon(Icons.schedule_rounded),
          text: whenLabel(context, event),
        ),
        if (event.series case final series?)
          HeroLine(
            icon: const Icon(Icons.repeat_rounded),
            text: repeatLine(
              l10n,
              everyWeeks: series.everyWeeks,
              firstOn: series.firstOn,
              untilOn: series.untilOn,
            ),
          ),
        if (place != null)
          HeroLine(
            icon: const Icon(Icons.place_rounded),
            text: place,
            onTap: () => onOpenPlace(place),
          ),
        if (link != null)
          HeroLine(
            icon: const Icon(Icons.videocam_rounded),
            text: shownLink(link),
            singleLine: true,
            trailing: FilledButton(
              style: AppTheme.heroPill(context),
              onPressed: () => onJoin(Uri.parse(link)),
              child: Text(l10n.eventJoin),
            ),
          ),
      ],
    );

    return ListView(
      padding: desktop
          ? const EdgeInsets.all(AppSpacing.lg)
          : const EdgeInsets.only(bottom: AppSpacing.lg),
      children: [
        hero,
        const SizedBox(height: AppSpacing.md),
        // Each its own child of the list, which stays lazy: a report
        // scrolled away is let go (its editor keeps what was typed).
        for (final child in <Widget>[
          if (notes != null && report.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            SectionHeader(title: l10n.eventPrepNotes),
          ],
          if (notes != null)
            LoomiaCard(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Text(
                  notes,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ),
          if (previousReport case final previous?) ...[
            const SizedBox(height: AppSpacing.md),
            _PreviousReportRow(
              day: previous.day,
              onTap: () => unawaited(
                showReportSheet(
                  context,
                  title: l10n.eventPreviousReport,
                  report: previous.report ?? const [],
                  day: previous.day,
                  followUps: previousFollowUps,
                  sent: previousSent,
                  onOpenEvent: () => openEvent(context, previous.id),
                ),
              ),
            ),
          ],
          if (report.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            ReportEditor(
              key: reportEditorKey(event, report),
              event: event,
              entries: report,
            ),
          ],
          if (onAddFollowUp case final onAdd?
              when report.isNotEmpty ||
                  followUps.isNotEmpty ||
                  sent.isNotEmpty) ...[
            SizedBox(height: report.isEmpty ? AppSpacing.lg : AppSpacing.sm),
            FollowUpsBlock(
              tasks: followUps,
              onAdd: onAdd,
              onOpen: (task) => onOpenTask?.call(task),
              onToggle: (task) => onToggleTask?.call(task),
              sent: sent,
              onRemoveSent: onRemoveSent,
            ),
          ],
          if (steps.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            SectionHeader(title: l10n.eventChecklist),
            LoomiaCard(
              child: Column(
                children: [
                  for (final (i, step) in steps.indexed) ...[
                    if (i > 0)
                      const Divider(
                        height: 1,
                        indent: AppSpacing.md,
                        endIndent: AppSpacing.md,
                      ),
                    ListTile(
                      onTap: switch (onEditStep) {
                        final edit? => () => edit(step),
                        null => null,
                      },
                      title: Text(stepLabel(event, step)),
                      subtitle: Text(
                        l10n.eventStepDue(
                          stepTiming(l10n, step.days),
                          stepDue(event, step),
                        ),
                      ),
                      trailing: TickRing(
                        onPressed: () =>
                            onTick(step, !event.stepsDone.containsKey(step.id)),
                        selected: event.stepsDone.containsKey(step.id),
                        tooltip: event.stepsDone.containsKey(step.id)
                            ? l10n.eventStepUntick(stepLabel(event, step))
                            : l10n.eventStepTick(stepLabel(event, step)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (event.done) ...[
            const SizedBox(height: AppSpacing.lg),
            _DoneBanner(
              text: l10n.eventDoneBanner(
                event.cameCount,
                event.attendees.length,
              ),
            ),
          ] else if (event.canMarkDone(now)) ...[
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: onMarkDone,
              child: Text(l10n.eventMarkWhoWasThere),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          SectionHeader(
            title: !event.done && event.goingCount < event.attendees.length
                ? l10n.eventPeopleGoing(
                    event.attendees.length,
                    event.goingCount,
                  )
                : l10n.eventPeople,
            actionLabel: event.done ? null : l10n.peoplePickerTitle,
            onAction: event.done ? null : onAddPeople,
          ),
          if (people.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Text(
                l10n.eventNoPeople,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.textMuted,
                ),
              ),
            )
          else
            LoomiaCard(
              child: Column(
                children: [
                  for (final (i, (:person, :attendee)) in people.indexed) ...[
                    if (i > 0)
                      const Divider(
                        height: 1,
                        indent: AppSpacing.md,
                        endIndent: AppSpacing.md,
                      ),
                    ContactRow(
                      name: person.name,
                      photoPath: person.photoPath,
                      subtitle: _status(l10n, person, attendee),
                      onTap: () => onOpenPerson(person),
                      trailing: event.done
                          ? null
                          : PopupMenuButton<VoidCallback>(
                              tooltip: l10n.eventPersonMore(person.name),
                              onSelected: (action) => action(),
                              itemBuilder: (context) => [
                                if (!attendee.going) ...[
                                  PopupMenuItem(
                                    value: () => onGoing(person),
                                    child: Text(l10n.eventGoing),
                                  ),
                                  PopupMenuItem(
                                    value: () => onFollowedUp(person),
                                    child: Text(l10n.eventFollowedUp),
                                  ),
                                ],
                                PopupMenuItem(
                                  value: () => onRemove(person),
                                  child: Text(l10n.eventRemoveFromEvent),
                                ),
                              ],
                            ),
                    ),
                  ],
                ],
              ),
            ),
        ])
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: desktop ? 0 : AppSpacing.md,
            ),
            child: child,
          ),
      ],
    );
  }

  String _status(AppLocalizations l10n, Person person, Attendee attendee) {
    final stage = stageLabel(l10n, person.stage);
    if (event.done) {
      return attendee.came
          ? l10n.eventPersonWasThere(stage)
          : l10n.eventPersonMissed(stage);
    }
    return switch (attendee) {
      Attendee(going: true) => l10n.eventPersonGoing(stage),
      Attendee(:final invitedOn?, :final followedUpOn?) =>
        l10n.eventPersonFollowedUp(stage, invitedOn, followedUpOn),
      Attendee(:final invitedOn?) => l10n.eventPersonInvitedOn(
        stage,
        invitedOn,
      ),
      _ => l10n.eventPersonInvited(stage),
    };
  }
}

/// "Previous report" and its day, opening it.
class _PreviousReportRow extends StatelessWidget {
  const _PreviousReportRow({required this.day, required this.onTap});

  final DateTime day;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = LoomiaColors.of(context);
    return LoomiaCard(
      child: ListTile(
        onTap: onTap,
        leading: Icon(Icons.history_rounded, color: colors.primaryText),
        title: Text(l10n.eventPreviousReport),
        subtitle: Text(l10n.reportDay(day)),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}

/// "Done · 4 of 5 were there": attendance is history from here.
class _DoneBanner extends StatelessWidget {
  const _DoneBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.ms,
      ),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(AppRadii.lg),
      ),
      child: Row(
        spacing: AppSpacing.ms,
        children: [
          Icon(Icons.check_rounded, color: scheme.onSecondaryContainer),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: scheme.onSecondaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}
