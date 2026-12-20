import 'package:loomia/features/contacts/domain/person_date.dart';

/// Where someone is in the relationship. One stage at a time; people move
/// forward and sometimes back.
enum Stage { prospect, customer, team }

/// How a prospect conversation stands. Only prospects have one.
enum ProspectStatus { interested, thinking, notNow, noReply }

/// Where someone is in a workflow (#57). The current step is the first whose
/// position is at least [atPosition], due its days after [lastTick]. All three
/// are set together or not at all.
typedef WorkflowPlace = ({
  String workflowId,
  num atPosition,
  DateTime lastTick,
});

/// Someone in the user's book.
///
/// Every text field is optional except [name]. A blank value is stored as null,
/// never as an empty string.
class Person {
  const Person({
    required this.id,
    required this.name,
    required this.stage,
    required this.stageSince,
    this.prospectStatus,
    this.phone,
    this.email,
    this.instagram,
    this.needs,
    this.products,
    this.bio,
    this.address,
    this.notes,
    this.why,
    this.currentLevel,
    this.targetLevel,
    this.targetLevelBy,
    this.monthlyVolumeTarget,
    this.ownGoal,
    this.timeAvailable,
    this.wouldLoveTo,
    this.strengths,
    this.stuckOn,
    this.place,
    this.pausedAt,
    this.currentStepId,
    this.stepLabel,
    this.dueOn,
    this.plannedEventId,
    this.needsNext = false,
    this.lastContactOn,
    this.photoPath,
    this.loyaltySince,
    this.loyaltyDay,
    this.loyaltyCheckedFor,
    this.loyaltyLaterUntil,
    this.nextLaterUntil,
    this.catchUpDismissedOn,
    this.tagIds = const {},
    this.dates = const [],
    this.updatedAt,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? stageSince,
       assert(
         prospectStatus == null || stage == Stage.prospect,
         'Only prospects have a status',
       );

  final String id;
  final String name;
  final Stage stage;

  /// When their current stage began. The database sets it on every stage
  /// change.
  final DateTime stageSince;

  /// When they were added to Loomia (`created_at`). An import never
  /// backdates it. Defaults to [stageSince]: added when their stage began.
  final DateTime createdAt;
  final ProspectStatus? prospectStatus;
  final String? phone;
  final String? email;
  final String? instagram;

  /// Free text: "Sleep, stress, dry skin".
  final String? needs;

  /// Free text: what they already use.
  final String? products;

  /// Free text: age, children, work. Stored in the `profession` column, which
  /// held only the job before #430.
  final String? bio;
  final String? address;
  final String? notes;

  /// Why they started. This and the five after it are a team member's own
  /// profile, in their words; shown while they are on the team.
  final String? why;

  /// Their rank or level now, as the user picked or typed it. This and the
  /// three after it are what the member said in conversation, never read
  /// from their book (#67), never summed or compared.
  final String? currentLevel;

  /// The rank they are aiming for.
  final String? targetLevel;

  /// The month they aim to reach [targetLevel] by: local midnight on the
  /// first of that month. Only with a [targetLevel].
  final DateTime? targetLevelBy;

  /// The volume they aim for each month, in the business model's unit.
  final double? monthlyVolumeTarget;

  /// Their own goal, not one set for them.
  final String? ownGoal;

  /// "3 evenings a week".
  final String? timeAvailable;
  final String? wouldLoveTo;
  final String? strengths;

  /// Where they are stuck.
  final String? stuckOn;

  /// Null when they follow no workflow.
  final WorkflowPlace? place;

  /// Set while paused: the NEXT STEP card rests, the place is kept.
  final DateTime? pausedAt;

  /// The server's answer (`current_step_id`): the step they are on. Null with
  /// no workflow or once done. Read-only: never written back.
  final String? currentStepId;

  /// Her own name for her current step (#607); null is the step's label.
  /// The server clears it once her step changes.
  final String? stepLabel;

  /// The server's answer (`due_on`): the day that step is due, local midnight.
  /// Null while paused, with no workflow, done, or planned. Read-only.
  final DateTime? dueOn;

  /// The server's answer (`planned_event_id`, #315): the open event of their
  /// current event step's type that they attend. Null on a plain step or
  /// before it is planned. Read-only.
  final String? plannedEventId;

  /// The server's answer (`needs_next`, #316): done with a workflow that has
  /// next options, or a customer done without an LRP. Today asks what's
  /// next. Read-only.
  final bool needsNext;

  /// The server's answer (`last_contact_on`): the latest day anything was
  /// logged with them, stage changes aside. Local midnight. Read-only.
  final DateTime? lastContactOn;

  /// The Storage path of their photo (#239); null shows initials. Written
  /// only by `PeopleRepository.setPhoto`.
  final String? photoPath;

  /// The day their LRP (loyalty setup) started, as local midnight; null
  /// without one (#255). Written only by `PeopleRepository.setLoyalty` and
  /// by ticking a loyalty step.
  final DateTime? loyaltySince;

  /// The day of the month their LRP renews, 1 to 28 (#317). Set with it.
  final int? loyaltyDay;

  /// The renewal last checked in about from Today, local midnight.
  /// Read-only: `check_loyalty` writes it.
  final DateTime? loyaltyCheckedFor;

  /// Later on the renewal from Today (#607): not asked before this day,
  /// local midnight. `check_loyalty` clears it.
  final DateTime? loyaltyLaterUntil;

  /// Later on what comes next from Today (#607): not asked before this day.
  final DateTime? nextLaterUntil;

  /// The day the user last said Not now to catching up with them, local
  /// midnight (#481). Catch up leaves them out for a month from it.
  final DateTime? catchUpDismissedOn;

  /// Their tags' ids, from `person_tag` (#332). Read-only: written by
  /// `set_person_tags`. May hold a tag deleted on another device until the
  /// next load, so readers resolve ids through the account's tags.
  final Set<String> tagIds;

  /// Birthdays and custom dates (#670), sorted by month then day.
  final List<PersonDate> dates;

  /// `updated_at` exactly as the server sent it, microseconds included: an
  /// undo hands it back to prove nothing changed since the tick (#372). Kept
  /// as text because a web `DateTime` drops the microseconds. Null when not
  /// read from the server.
  final String? updatedAt;

  Person withStatus(ProspectStatus? status) =>
      _copy(prospectStatus: status, tagIds: tagIds);

  Person withTagIds(Set<String> tagIds) =>
      _copy(prospectStatus: prospectStatus, tagIds: tagIds);

  /// [dates] sorted by month then day, as [dates] always is.
  Person withDates(List<PersonDate> dates) => _copy(
    prospectStatus: prospectStatus,
    tagIds: tagIds,
    dates: [...dates]..sort(byMonthDay),
  );

  Person _copy({
    required ProspectStatus? prospectStatus,
    required Set<String> tagIds,
    List<PersonDate>? dates,
  }) => Person(
    id: id,
    name: name,
    stage: stage,
    stageSince: stageSince,
    createdAt: createdAt,
    prospectStatus: prospectStatus,
    phone: phone,
    email: email,
    instagram: instagram,
    needs: needs,
    products: products,
    bio: bio,
    address: address,
    notes: notes,
    why: why,
    currentLevel: currentLevel,
    targetLevel: targetLevel,
    targetLevelBy: targetLevelBy,
    monthlyVolumeTarget: monthlyVolumeTarget,
    ownGoal: ownGoal,
    timeAvailable: timeAvailable,
    wouldLoveTo: wouldLoveTo,
    strengths: strengths,
    stuckOn: stuckOn,
    place: place,
    pausedAt: pausedAt,
    currentStepId: currentStepId,
    stepLabel: stepLabel,
    dueOn: dueOn,
    plannedEventId: plannedEventId,
    needsNext: needsNext,
    lastContactOn: lastContactOn,
    photoPath: photoPath,
    loyaltySince: loyaltySince,
    loyaltyDay: loyaltyDay,
    loyaltyCheckedFor: loyaltyCheckedFor,
    loyaltyLaterUntil: loyaltyLaterUntil,
    nextLaterUntil: nextLaterUntil,
    catchUpDismissedOn: catchUpDismissedOn,
    tagIds: tagIds,
    dates: dates ?? this.dates,
    updatedAt: updatedAt,
  );
}

/// What Add someone collects.
typedef PersonDraft = ({
  String name,
  Stage stage,
  String? phone,
  String? email,
  String? instagram,
});
