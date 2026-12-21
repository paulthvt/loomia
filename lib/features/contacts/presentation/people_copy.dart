import 'package:loomia/core/business_model/business_model.dart';
import 'package:loomia/core/ui/loomia_avatar.dart';
import 'package:loomia/core/ui/sprout_icon.dart';
import 'package:loomia/features/contacts/domain/activity.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/workflows/domain/progress.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// User-facing words for the contacts domain. Copy, so it lives in
/// presentation.
String stageLabel(AppLocalizations l10n, Stage stage) => switch (stage) {
  Stage.prospect => l10n.stageProspect,
  Stage.customer => l10n.stageCustomer,
  Stage.team => l10n.stageTeam,
};

/// A stage's sign, on avatars and the stage chips (#671): a sprout, a bag,
/// a group. Neutral, never a rank. Sized and coloured by the [IconTheme].
Widget stageIcon(Stage stage) => switch (stage) {
  Stage.prospect => const SproutIcon(),
  Stage.customer => const Icon(Icons.shopping_bag_outlined),
  Stage.team => const Icon(Icons.group_outlined),
};

AvatarBadge stageBadge(AppLocalizations l10n, Stage stage) =>
    (icon: stageIcon(stage), label: stageLabel(l10n, stage));

String statusLabel(AppLocalizations l10n, ProspectStatus status) =>
    switch (status) {
      ProspectStatus.interested => l10n.statusInterested,
      ProspectStatus.thinking => l10n.statusThinking,
      ProspectStatus.notNow => l10n.statusNotNow,
      ProspectStatus.noReply => l10n.statusNoReply,
    };

String peopleFailureCopy(AppLocalizations l10n, PeopleFailure failure) =>
    switch (failure) {
      PeopleFailure.network => l10n.peopleFailureNetwork,
      PeopleFailure.unknown => l10n.peopleFailureUnknown,
    };

/// The second line of a person's row: paused, else their bio, else nothing.
String? contactSubtitle(AppLocalizations l10n, Person person) =>
    switch (person.pausedAt?.toLocal()) {
      final since? when person.prospectStatus == ProspectStatus.notNow =>
        l10n.contactPausedNotNow(since),
      final since? => l10n.contactPaused(since),
      null => person.bio,
    };

/// When a step is due, counted in calendar days from [today].
String dueLabel(AppLocalizations l10n, DateTime due, DateTime today) =>
    switch (daysBetween(today, due)) {
      < 0 && final late => l10n.nextStepLate(-late),
      0 => l10n.nextStepDueToday,
      1 => l10n.nextStepDueTomorrow,
      <= 6 && final days => l10n.nextStepDueInDays(days),
      _ => l10n.nextStepDueOn(due),
    };

/// The first word of a name, for titles that speak about the person.
String firstName(Person person) =>
    person.name.trim().split(RegExp(r'\s+')).first;

String moveToLabel(AppLocalizations l10n, Stage stage) => switch (stage) {
  Stage.prospect => l10n.contactMoveToProspects,
  Stage.customer => l10n.contactMoveToCustomers,
  Stage.team => l10n.contactMoveToTeam,
};

/// The Change stage title: "Sarah is now a customer".
String movedTitle(AppLocalizations l10n, String name, Stage stage) =>
    switch (stage) {
      Stage.prospect => l10n.changeStageToProspect(name),
      Stage.customer => l10n.changeStageToCustomer(name),
      Stage.team => l10n.changeStageToTeam(name),
    };

/// The same, for [count] people: "These 3 are now customers".
String movedManyTitle(AppLocalizations l10n, int count, Stage stage) =>
    switch (stage) {
      Stage.prospect => l10n.changeStageManyToProspect(count),
      Stage.customer => l10n.changeStageManyToCustomer(count),
      Stage.team => l10n.changeStageManyToTeam(count),
    };

/// Null for stage and loyalty entries, which the user never picks: their
/// title already says what happened.
String? kindLabel(AppLocalizations l10n, ActivityKind kind) => switch (kind) {
  ActivityKind.note => l10n.activityKindNote,
  ActivityKind.call => l10n.activityKindCall,
  ActivityKind.message => l10n.activityKindMessage,
  ActivityKind.order => l10n.activityKindOrder,
  ActivityKind.meeting => l10n.activityKindMeeting,
  ActivityKind.stage => null,
  ActivityKind.step => l10n.activityKindStep,
  ActivityKind.event => l10n.activityKindEvent,
  ActivityKind.reminder => l10n.activityKindReminder,
  ActivityKind.loyaltyStart || ActivityKind.loyaltyStop => null,
};

/// What the user wrote; for a stage or loyalty entry, what changed; for an
/// order with an amount, "Order · 100 PV". A person is never created with a stage entry, so
/// one to prospects is always a way back.
String activityTitle(
  AppLocalizations l10n,
  Activity activity,
  BusinessModel model,
) {
  final amount = activity.amount;
  if (amount != null) return l10n.historyOrder(model.name, amount);
  if (activity.kind == ActivityKind.loyaltyStart) {
    return l10n.historyLoyaltyStarted(model.name);
  }
  if (activity.kind == ActivityKind.loyaltyStop) {
    return l10n.historyLoyaltyStopped(model.name);
  }
  return switch (activity.stage) {
    null => activity.text!,
    Stage.prospect => l10n.historyBackToProspects,
    Stage.customer => l10n.historyBecameCustomer,
    Stage.team => l10n.historyJoinedTeam,
  };
}

/// "13 October" this year, "13 October 2024" before.
String dayLabel(AppLocalizations l10n, DateTime day, DateTime today) =>
    day.year == today.year
    ? l10n.historyDay(day)
    : l10n.historyDayWithYear(day);

/// "13 October · Call"; a stage entry has the day alone. An order with an
/// amount already says Order in its title: the day, then its note if any.
String activityMeta(AppLocalizations l10n, Activity activity, DateTime today) {
  final day = dayLabel(l10n, activity.day, today);
  if (activity.amount != null) {
    final note = activity.text;
    return note == null ? day : l10n.historyOrderMeta(day, note);
  }
  final kind = kindLabel(l10n, activity.kind);
  return kind == null ? day : l10n.historyMeta(day, kind);
}

/// What a date is: Birthday, or the name the user gave it (#670).
String dateName(AppLocalizations l10n, PersonDate date) => switch (date.kind) {
  DateKind.birthday => l10n.dateBirthday,
  DateKind.custom => date.label ?? '',
};

/// "March 12 · turns 41" for a birthday, "June 15 · 15 years" for a named
/// date, counted at its next occurrence from [today]; the day alone without
/// a year.
String dateLine(AppLocalizations l10n, PersonDate date, DateTime today) {
  final next = nextOccurrence(date, today);
  return dateWithYears(l10n, date, next, l10n.dateDayValue(next));
}

/// [head] followed by the age or the years [date] counts on [occurrence]:
/// "Birthday in 2 days · turns 41"; [head] alone without a year.
String dateWithYears(
  AppLocalizations l10n,
  PersonDate date,
  DateTime occurrence,
  String head,
) => switch (dateYears(l10n, date, occurrence)) {
  null => head,
  final years => l10n.dateLine(head, years),
};

/// The age or the years [date] counts on [occurrence]: "turns 41" for a
/// birthday, "15 years" for a named date; null without a year.
String? dateYears(
  AppLocalizations l10n,
  PersonDate date,
  DateTime occurrence,
) => switch (yearsAt(date, occurrence)) {
  null => null,
  final years =>
    date.kind == DateKind.birthday
        ? l10n.dateTurns(years)
        : l10n.dateYears(years),
};

/// A date's yearly reminder: "3 days before"; "No reminder" for none.
String remindAheadLabel(AppLocalizations l10n, int? days) => switch (days) {
  null => l10n.dateNoReminder,
  0 => l10n.dateOnTheDay,
  3 => l10n.dateThreeDaysBefore,
  7 => l10n.dateWeekBefore,
  _ => throw ArgumentError.value(days, 'days', 'not in remindAheadChoices'),
};
