import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:loomia/app/router/routes.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/repeat/repeat_fields.dart';
import 'package:loomia/core/ui/action_item.dart';
import 'package:loomia/core/ui/animated_rows.dart';
import 'package:loomia/core/ui/loomia_card.dart';
import 'package:loomia/core/ui/loomia_chip.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/core/ui/section_header.dart';
import 'package:loomia/core/ui/slide_swap.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/calendar/domain/missed.dart';
import 'package:loomia/features/calendar/presentation/calendar_controller.dart';
import 'package:loomia/features/calendar/presentation/calendar_page.dart';
import 'package:loomia/features/calendar/presentation/event_row.dart';
import 'package:loomia/features/calendar/presentation/plan_sheet.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/presentation/change_stage_sheet.dart';
import 'package:loomia/features/contacts/presentation/change_workflow_sheet.dart';
import 'package:loomia/features/contacts/presentation/contacts_page.dart';
import 'package:loomia/features/contacts/presentation/people_controller.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/features/contacts/presentation/undo_tick.dart';
import 'package:loomia/features/contacts/presentation/whats_next_sheet.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:loomia/features/messages/presentation/message_sheet.dart';
import 'package:loomia/features/messages/presentation/message_templates_controller.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/tasks/presentation/task_sheet.dart';
import 'package:loomia/features/tasks/presentation/tasks_controller.dart';
import 'package:loomia/features/tasks/presentation/toggle_task.dart';
import 'package:loomia/features/workflows/domain/event_workflow.dart';
import 'package:loomia/features/workflows/domain/progress.dart';
import 'package:loomia/features/workflows/domain/workflow.dart';
import 'package:loomia/features/workflows/presentation/event_workflows_controller.dart';
import 'package:loomia/features/workflows/presentation/step_action_sheet.dart';
import 'package:loomia/features/workflows/presentation/workflows_controller.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// `NEXT STEP` on a contact: their tasks (#607, were reminders #217), then what to do next in
/// their workflow, or what comes after it. Reads the workflows and saves
/// through the book.
class NextStepSection extends ConsumerStatefulWidget {
  const NextStepSection({required this.person, super.key});

  final Person person;

  @override
  ConsumerState<NextStepSection> createState() => _NextStepSectionState();
}

class _NextStepSectionState extends ConsumerState<NextStepSection> {
  /// A write is in flight: its buttons are gone or disabled, so a second tap
  /// can't tick the next step too.
  bool _busy = false;

  /// Tasks whose tick is in flight.
  final Set<String> _busyTasks = {};

  Future<void> _tickTask(Task task) async {
    if (!_busyTasks.add(task.id)) return;
    setState(() {});
    await toggleTask(context, ref, task);
    if (mounted) setState(() => _busyTasks.remove(task.id));
  }

  Future<void> _tickStep(OnStep step) async {
    if (_busy) return;
    setState(() => _busy = true);
    await tickStep(context, ref, widget.person, step);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _run(
    Future<void> Function(PeopleController people) write,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    await writePeople(context, ref, write);
    if (mounted) setState(() => _busy = false);
  }

  /// Plan on an event step: the event, then the book reloads.
  Future<void> _plan(EventWorkflow type) async {
    if (_busy) return;
    setState(() => _busy = true);
    await planEvent(context, widget.person, type);
    if (mounted) setState(() => _busy = false);
  }

  /// Later on an event step: a day from tomorrow, three days out to start.
  Future<void> _later(OnStep step) async {
    final day = await pickLater(context);
    if (day == null || !mounted) return;
    await _run((people) => people.postponeStep(widget.person, step, day));
  }

  @override
  Widget build(BuildContext context) {
    final person = widget.person;
    final provider = workflowsProvider(ref.watch(accountProvider)?.email);
    final workflows = ref.watch(provider);
    final list = workflows.value;
    // Paused needs no workflow; everything else waits for them.
    final waiting = list == null && person.pausedAt == null;
    final workflow = findWorkflow(list ?? const [], person.place?.workflowId);
    final owner = ref.watch(accountProvider)?.email;
    final events = ref.watch(eventsProvider(owner)).value ?? const [];
    final types = ref.watch(eventWorkflowsProvider(owner)).value;
    final tasks = tasksAbout(
      ref.watch(tasksProvider(owner)).value ?? const [],
      person.id,
    );
    final timeline = workflow == null
        ? null
        // Relative to wherever the person is open: under Contacts or above
        // the import screen (see Routes.importedContactLocation).
        : () => unawaited(
            context.push(
              '${GoRouterState.of(context).matchedLocation}/'
              '${Routes.contactWorkflowSegment}',
            ),
          );
    return NextStepCard(
      person: person,
      tasks: tasks,
      progress: waiting ? null : progressOf(person, workflow),
      waiting: waiting,
      onRetry: waiting && workflows.hasError
          ? () => ref.invalidate(provider)
          : null,
      offline: workflows.error == PeopleFailure.network,
      onOpen: timeline,
      // Already on her page: the sheet's link is her whole workflow.
      onEditStep: (step) => unawaited(
        editStep(
          context,
          ref,
          person,
          step,
          onOpen: timeline,
          openLabel: AppLocalizations.of(context).stepActionSeeWorkflow,
        ),
      ),
      today: today(),
      busy: _busy,
      onTick: (step) => unawaited(_tickStep(step)),
      events: events,
      // Until the types load, Plan has nothing to plan.
      onPlan: types == null
          ? null
          : (step) {
              if (findEventWorkflow(types, step.step.eventWorkflowId)
                  case final type?) {
                unawaited(_plan(type));
              }
            },
      onLater: (step) => unawaited(_later(step)),
      templates: watchMessageTemplates(ref),
      onMessage: (step) => unawaited(
        showMessageSheet(
          context,
          person,
          templateId: step.step.messageTemplateId,
          step: true,
        ),
      ),
      onOpenEvent: (id) => openEvent(context, id),
      onWhatsNext: workflow == null || list == null
          ? null
          : () => unawaited(showWhatsNext(context, person, workflow, list)),
      onResume: () =>
          unawaited(_run((people) => people.resume(person, today()))),
      onNotNow: () => unawaited(_run((people) => people.pause(person))),
      onFollowWith: () => unawaited(showChangeWorkflow(context, [person])),
      onBecameCustomer: () =>
          unawaited(showChangeStage(context, [person], Stage.customer)),
      busyTasks: _busyTasks,
      onTickTask: (task) => unawaited(_tickTask(task)),
      onEditTask: (task) =>
          unawaited(showTask(context, day: task.dueOn, editing: task)),
      onAddTask: () =>
          unawaited(showTask(context, day: today(), about: person)),
    );
  }
}

/// The card itself, in each of its states. A pure view.
class NextStepCard extends StatelessWidget {
  const NextStepCard({
    required this.person,
    required this.progress,
    required this.today,
    required this.onTick,
    required this.onResume,
    required this.onNotNow,
    required this.onFollowWith,
    required this.onBecameCustomer,
    this.onOpen,
    this.onEditStep,
    this.events = const [],
    this.onPlan,
    this.onLater,
    this.templates = const [],
    this.onMessage,
    this.onOpenEvent,
    this.onWhatsNext,
    this.busy = false,
    this.waiting = false,
    this.onRetry,
    this.offline = false,
    this.tasks = const [],
    this.busyTasks = const {},
    this.onTickTask,
    this.onEditTask,
    this.onAddTask,
    super.key,
  });

  final Person person;

  /// Null: no workflow.
  final WorkflowProgress? progress;
  final DateTime today;
  final ValueChanged<OnStep> onTick;
  final VoidCallback onResume;

  /// "Not now" on a finished prospect: pauses them.
  final VoidCallback onNotNow;
  final VoidCallback onFollowWith;
  final VoidCallback onBecameCustomer;

  /// Opens the whole workflow; null with none to show.
  final VoidCallback? onOpen;

  /// A plain step's card (#607): opens its sheet; null, [onOpen] instead.
  /// An event step's card keeps [onOpen].
  final ValueChanged<OnStep>? onEditStep;

  /// The calendar, for a planned step's event and a missed one (#315).
  final List<CalendarEvent> events;

  /// Plan and Later on an event step; null disables them.
  final ValueChanged<OnStep>? onPlan;
  final ValueChanged<OnStep>? onLater;

  /// A step with one of these templates offers Message (#628).
  final List<MessageTemplate> templates;
  final ValueChanged<OnStep>? onMessage;

  /// A planned step's row: opens its event.
  final ValueChanged<String>? onOpenEvent;

  /// Done and asked what comes next (`needsNext`, #316): opens the sheet.
  final VoidCallback? onWhatsNext;

  /// A write is in flight: no tick, buttons disabled.
  final bool busy;

  /// The workflows are loading, or failed to when [onRetry] is set: the
  /// card says so, the reminders are there already.
  final bool waiting;
  final VoidCallback? onRetry;

  /// With [onRetry]: the workflows failed because the server is unreachable.
  final bool offline;

  /// Their open tasks (#607), soonest first, future ones included.
  final List<Task> tasks;

  /// Tasks whose tick is in flight.
  final Set<String> busyTasks;

  /// Null: not offered (previews).
  final ValueChanged<Task>? onTickTask;
  final ValueChanged<Task>? onEditTask;
  final VoidCallback? onAddTask;

  VoidCallback? _unlessBusy(VoidCallback action) => busy ? null : action;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final name = firstName(person);
    final followWith = OutlinedButton(
      onPressed: onFollowWith,
      child: Text(l10n.nextStepFollowWith),
    );

    // The workflow's name and "2 of 4" go on the step's own row: the header
    // sits above reminders too.
    final header = switch (progress) {
      Done(:final workflow) when !waiting => l10n.nextStepDoneTitle(
        workflow.name,
      ),
      _ => l10n.nextStepTitle,
    };
    final retry = onRetry;
    // Soonest first, the step among the tasks; on a tie, the step first.
    // Tasks are sorted, so those before the step are a prefix.
    final cut = switch (progress) {
      final OnStep on when !waiting => tasks.indexWhere(
        (task) => !task.dueOn.isBefore(on.due),
      ),
      _ => -1,
    };
    final before = cut == -1 ? tasks.length : cut;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: header,
          actionLabel: onAddTask == null ? null : l10n.reminderAdd,
          actionIcon: Icons.add_rounded,
          onAction: onAddTask,
        ),
        AnimatedRows(
          spacing: AppSpacing.ms,
          gap: RowGap.below,
          slideOut: true,
          children: [
            for (final task in tasks.take(before)) _task(context, l10n, task),
          ],
        ),
        // A new state (the last step ticked: Done) slides in whole; a new
        // step slides in just its card, in `_step`.
        SlideSwap(
          child: KeyedSubtree(
            key: ValueKey(waiting ? 'waiting' : progress.runtimeType),
            child: waiting
                ? _Panel(
                    body: retry == null
                        ? null
                        : offline
                        ? l10n.offlineInline
                        : l10n.nextStepLoadFailed,
                    actions: [
                      if (retry != null)
                        TextButton(
                          onPressed: retry,
                          child: Text(l10n.contactsRetry),
                        )
                      else
                        const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  )
                : switch (progress) {
                    final OnStep on => _step(context, l10n, on),
                    final Planned planned => _planned(context, l10n, planned),
                    Done(:final workflow) when person.needsNext => _Panel(
                      onOpen: onOpen,
                      title: l10n.nextWhatTitle(name),
                      body: l10n.nextWhatDone(workflow.name),
                      actions: [
                        FilledButton(
                          onPressed: switch (onWhatsNext) {
                            final open? => _unlessBusy(open),
                            null => null,
                          },
                          child: Text(l10n.nextWhatChoose),
                        ),
                      ],
                    ),
                    Done(:final workflow) when person.stage == Stage.prospect =>
                      _Panel(
                        onOpen: onOpen,
                        title: l10n.nextStepHowDidItEnd(name),
                        body: l10n.nextStepAllDoneProspect(
                          workflow.steps.length,
                        ),
                        actions: [
                          FilledButton(
                            onPressed: _unlessBusy(onBecameCustomer),
                            child: Text(l10n.nextStepBecameCustomer),
                          ),
                          OutlinedButton(
                            onPressed: _unlessBusy(onNotNow),
                            child: Text(l10n.statusNotNow),
                          ),
                        ],
                      ),
                    Done(:final workflow) => _Panel(
                      onOpen: onOpen,
                      body: l10n.nextStepAllDoneWith(
                        workflow.steps.length,
                        name,
                      ),
                      actions: [followWith],
                    ),
                    Paused(:final since) => _Panel(
                      onOpen: onOpen,
                      body: l10n.nextStepPausedSince(since.toLocal()),
                      actions: [
                        OutlinedButton(
                          onPressed: _unlessBusy(onResume),
                          child: Text(l10n.contactResume),
                        ),
                      ],
                    ),
                    null => _Panel(
                      // With tasks above, "nothing planned" would be
                      // wrong: only the workflow is missing.
                      body: tasks.isEmpty
                          ? l10n.nextStepNothingPlanned
                          : l10n.nextStepNoWorkflow,
                      actions: [followWith],
                    ),
                  },
          ),
        ),
        AnimatedRows(
          spacing: AppSpacing.ms,
          gap: RowGap.above,
          slideOut: true,
          children: [
            for (final task in tasks.skip(before)) _task(context, l10n, task),
          ],
        ),
      ],
    );
  }

  /// When, as a chip: accent late, amber due today, neutral later.
  Widget _dueChip(AppLocalizations l10n, DateTime due) => DateChip(
    dueLabel(l10n, due, today),
    tone: switch (daysBetween(today, due)) {
      < 0 => ChipTone.accent,
      0 => ChipTone.primary,
      _ => ChipTone.neutral,
    },
  );

  Widget _task(BuildContext context, AppLocalizations l10n, Task task) {
    final tick = onTickTask;
    final edit = onEditTask;
    return ActionItem(
      key: ValueKey(task.key),
      name: person.name,
      icon: Icons.schedule_rounded,
      title: task.title,
      reason: task.note,
      tag: repeatBadge(context, task.repeat),
      chip: _dueChip(l10n, task.dueOn),
      onOpen: edit == null ? null : () => edit(task),
      onResolve: tick == null ? null : () => tick(task),
      resolved: busyTasks.contains(task.id),
      resolveLabel: l10n.nextStepMarkDone(task.title),
    );
  }

  Widget _step(BuildContext context, AppLocalizations l10n, OnStep on) {
    final missed = on.isEvent ? missedEvent(person, on.step, events) : null;
    return SlideSwap(
      child: ActionItem(
        key: ValueKey(on.step.id),
        name: person.name,
        icon: Icons.route_rounded,
        title: on.label,
        // Missed says when itself; otherwise the note, and when as a chip.
        reason: switch (missed) {
          final event? => l10n.nextStepMissed(
            event.title,
            event.startsAt.toLocal(),
          ),
          null => on.step.note,
        },
        detail: l10n.nextStepProgress(on.workflow.name, on.index, on.total),
        chip: missed == null ? _dueChip(l10n, on.due) : null,
        onOpen: switch (onEditStep) {
          final edit? when !on.isEvent => () => edit(on),
          _ => onOpen,
        },
        onResolve: () => onTick(on),
        resolved: busy,
        resolveLabel: l10n.nextStepMarkDone(on.label),
        actions: _actions(context, l10n, on),
      ),
    );
  }

  /// Plan and Later on an event step, Message between them with a template;
  /// Message and Mark as done on a plain step with one; else the ring.
  List<Widget>? _actions(
    BuildContext context,
    AppLocalizations l10n,
    OnStep on,
  ) {
    final message = onMessage;
    final offer =
        message != null &&
        findTemplate(templates, on.step.messageTemplateId) != null;
    final send = messageButton(
      context,
      onPressed: busy || !offer ? null : () => message(on),
    );
    if (on.isEvent) {
      return [
        ...planButtons(
          context,
          onPlan: busy || onPlan == null ? null : () => onPlan!(on),
          onLater: busy || onLater == null ? null : () => onLater!(on),
        ),
      ]..insertAll(1, [if (offer) send]);
    }
    if (!offer) return null;
    return [
      send,
      TextButton(
        onPressed: busy ? null : () => onTick(on),
        child: Text(l10n.actionMarkAsDone),
      ),
    ];
  }

  /// Waiting for its event: the event's title and when; opens it.
  Widget _planned(BuildContext context, AppLocalizations l10n, Planned on) {
    final event = events.where((e) => e.id == on.eventId).firstOrNull;
    final open = onOpenEvent;
    return SlideSwap(
      child: ActionItem(
        key: ValueKey('${on.step.id}:${on.eventId}'),
        name: person.name,
        icon: Icons.event_rounded,
        title: event?.title ?? on.label,
        reason: event == null
            ? l10n.nextStepPlanned
            : l10n.nextStepPlannedWhen(whenLabel(context, event)),
        detail: l10n.nextStepProgress(on.workflow.name, on.index, on.total),
        onOpen: open == null ? null : () => open(on.eventId),
      ),
    );
  }
}

/// [step]'s sheet (#607): renamed, put off or skipped, for [person] only.
/// [onOpen] and [openLabel]: the sheet's link (her page from Today, her
/// workflow from her page).
Future<void> editStep(
  BuildContext context,
  WidgetRef ref,
  Person person,
  OnStep step, {
  VoidCallback? onOpen,
  String? openLabel,
}) {
  final l10n = AppLocalizations.of(context);
  final name = firstName(person);
  final owner = ref.read(accountProvider)?.email;
  final people = ref.read(peopleProvider(owner).notifier);
  final messenger = ScaffoldMessenger.of(context);
  // Her step moved on elsewhere: nothing to change, the book reads again.
  Future<void> onCurrent(Future<void> Function() write) async {
    try {
      await write();
    } on StepMoved {
      ref.invalidate(peopleProvider(owner));
      messenger.showSnackBar(SnackBar(content: Text(l10n.stepActionMoved)));
    }
  }

  return showStepAction(
    context,
    title: step.label,
    due: step.due,
    origin: l10n.nextStepProgress(step.workflow.name, step.index, step.total),
    onlyFor: l10n.stepActionOnlyThem(name),
    skipConfirm: l10n.stepActionSkipFor(name),
    onOpenPerson: onOpen,
    openLabel: openLabel,
    onSave: (title, day) => onCurrent(() async {
      if (title != step.label) {
        // Back to the workflow's own words: no name of hers.
        await people.renameStep(
          person,
          title == step.step.label ? null : title,
        );
      }
      if (day != step.due) await people.postponeStep(person, step, day);
    }),
    onSkip: () => onCurrent(() => people.skipStep(person, step, today())),
  );
}

/// Plan (tonal) and Later on an event step, here and on Today (#315). Null
/// callbacks disable them.
List<Widget> planButtons(
  BuildContext context, {
  required VoidCallback? onPlan,
  required VoidCallback? onLater,
}) {
  final l10n = AppLocalizations.of(context);
  return [
    FilledButton.tonal(
      style: AppTheme.tonal(context),
      onPressed: onPlan,
      child: Text(l10n.nextStepPlan),
    ),
    TextButton(onPressed: onLater, child: Text(l10n.nextStepLater)),
  ];
}

/// A card with an optional title, a line, and its buttons.
class _Panel extends StatelessWidget {
  const _Panel({required this.actions, this.title, this.body, this.onOpen});

  final VoidCallback? onOpen;
  final String? title;
  final String? body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = title;
    final text = body;

    return LoomiaCard(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [
            if (heading != null)
              Text(heading, style: theme.textTheme.titleMedium),
            if (text != null)
              Text(
                text,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: LoomiaColors.of(context).textMuted,
                ),
              ),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: actions,
            ),
          ],
        ),
      ),
    );
  }
}
