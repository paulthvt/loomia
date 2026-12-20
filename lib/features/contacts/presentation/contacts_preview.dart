import 'package:flutter/widget_previews.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/business_model/business_model.dart';
import 'package:loomia/core/ui/preview_photo.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/contacts/domain/tag.dart';
import 'package:loomia/features/contacts/presentation/contact_details.dart';
import 'package:loomia/features/contacts/presentation/contact_list.dart';
import 'package:loomia/features/contacts/presentation/date_sheet.dart';
import 'package:loomia/features/contacts/presentation/next_step_section.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/workflows/domain/progress.dart';
import 'package:loomia/features/workflows/domain/workflow.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

/// Contacts and a person in both modes, for `flutter widget-preview start`.
///
/// The sample book lives here and only here. Nothing in the app imports this
/// file.
@Preview(group: 'Contacts', name: 'List — light', size: Size(390, 844))
Widget contactsMobileLight() => _app(AppTheme.light, _list());

@Preview(group: 'Contacts', name: 'List — dark', size: Size(390, 844))
Widget contactsMobileDark() => _app(AppTheme.dark, _list());

@Preview(group: 'Contacts', name: 'Person — light', size: Size(390, 844))
Widget contactMobileLight() => _app(AppTheme.light, _details(onBack: () {}));

@Preview(group: 'Contacts', name: 'Person — dark', size: Size(390, 844))
Widget contactMobileDark() => _app(AppTheme.dark, _details(onBack: () {}));

@Preview(
  group: 'Contacts',
  name: 'Person — photo — light',
  size: Size(390, 844),
)
Widget contactPhotoMobileLight() => _app(
  AppTheme.light,
  _details(photo: MemoryImage(previewPhoto), onBack: () {}),
);

@Preview(
  group: 'Contacts',
  name: 'Customer — LRP — light',
  size: Size(390, 844),
)
Widget customerMobileLight() =>
    _app(AppTheme.light, _details(person: _sample[1], onBack: () {}));

/// As in Figma "Contact — Info with dates" (#670): no next step, so Info
/// shows.
@Preview(
  group: 'Contacts',
  name: 'Person — dates — light',
  size: Size(390, 844),
)
Widget contactDatesMobileLight() =>
    _app(AppTheme.light, _details(person: _withDates, onBack: () {}));

/// As in Figma "Edit a date sheet — Other, with Delete" (#670).
@Preview(group: 'Contacts', name: 'Date sheet — light', size: Size(390, 844))
Widget dateSheetLight() => _app(
  AppTheme.light,
  const Align(
    alignment: Alignment.bottomCenter,
    child: DateForm(editing: _wedding),
  ),
);

const _wedding = PersonDate(
  id: 'd2',
  kind: DateKind.custom,
  label: 'Wedding',
  month: 6,
  day: 15,
  year: 2011,
  remindAhead: 7,
  updatedAt: '2026-09-01T00:00:00Z',
);

final _withDates = Person(
  id: 'p1',
  name: 'Marie Dupont',
  stage: Stage.customer,
  bio: 'Nurse',
  needs: 'Sleep, stress',
  phone: '06 12 34 56 78',
  stageSince: DateTime.utc(2020, 6, 4),
  dates: const [
    PersonDate(
      id: 'd1',
      kind: DateKind.birthday,
      month: 3,
      day: 12,
      year: 1986,
      remindAhead: 3,
      updatedAt: '2026-09-01T00:00:00Z',
    ),
    PersonDate(
      id: 'd3',
      kind: DateKind.custom,
      label: 'Customer since',
      month: 6,
      day: 4,
      year: 2020,
      updatedAt: '2026-09-01T00:00:00Z',
    ),
  ],
);

@Preview(group: 'Contacts', name: 'Team member — light', size: Size(390, 844))
Widget teamMemberMobileLight() =>
    _app(AppTheme.light, _details(person: _sample[2], onBack: () {}));

@Preview(group: 'Contacts', name: 'Desktop — light', size: Size(1440, 900))
Widget contactsDesktopLight() => _app(
  AppTheme.light,
  Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        width: 440,
        child: _list(selectedId: _sample.first.id, showRefresh: true),
      ),
      Expanded(child: _details()),
    ],
  ),
);

final _samples = Workflow(
  id: 'w1',
  stage: Stage.prospect,
  name: 'Samples',
  isDefault: true,
  steps: [
    for (final (index, (label, days)) in [
      ('Send a first message', 0),
      ('Send the samples', 1),
      ('Samples arrived', 4),
      ('Ask how the samples went', 3),
      ('Follow up', 7),
    ].indexed)
      WorkflowStep(
        id: 's${index + 1}',
        position: index + 1,
        label: label,
        days: days,
      ),
  ],
);

// A fixed day, so the golden never changes with the calendar.
final _previewToday = DateTime(2026, 9, 29);

// As in Figma "Tags — #332".
const _tags = [
  Tag(id: 'lyon', name: 'Lyon', color: TagColor.sage),
  Tag(id: 'sleep', name: 'Sleep', color: TagColor.sky),
  Tag(id: 'workshop', name: 'Workshop May', color: TagColor.sand),
];

final _sample = [
  Person(
    id: 'p1',
    name: 'Marie Dupont',
    stage: Stage.prospect,
    prospectStatus: ProspectStatus.thinking,
    phone: '06 12 34 56 78',
    email: 'marie@example.com',
    needs: 'Sleep, stress',
    bio: 'Nurse',
    notes: 'Met at the Saturday market. Asked about lavender.',
    stageSince: DateTime.utc(2026, 3, 4),
    tagIds: const {'lyon', 'sleep', 'workshop'},
  ),
  Person(
    id: 'p2',
    name: 'Lucas Martin',
    stage: Stage.customer,
    products: 'Lavender, Peppermint',
    needs: 'Headaches',
    stageSince: DateTime.utc(2026, 5, 1),
    // An earlier year, so the line always reads the same date.
    loyaltySince: DateTime(2025, 11, 12),
  ),
  Person(
    id: 'p3',
    name: 'Hélène Bernard',
    stage: Stage.team,
    instagram: 'helene.b',
    bio: 'Yoga teacher',
    why: 'More time with my kids, on my own hours',
    ownGoal: 'Cover the family holidays by next summer',
    timeAvailable: 'Two evenings a week',
    wouldLoveTo: 'Run a workshop at the studio',
    strengths: 'Warm, great with beginners',
    stuckOn: 'Talking about it without feeling pushy',
    stageSince: DateTime.utc(2025, 11, 12),
  ),
  Person(
    id: 'p4',
    name: 'Sarah Cohen',
    stage: Stage.prospect,
    stageSince: DateTime.utc(2026, 9, 20),
  ),
];

Widget _list({String? selectedId, bool showRefresh = false}) => ContactList(
  people: _sample,
  onOpen: (_) {},
  onAdd: () {},
  onRefresh: () async {},
  onMove: (_, _) async => false,
  onChangeWorkflow: (_) async => false,
  onDelete: (_) async => false,
  onTag: (_) async => false,
  tags: _tags,
  model: BusinessModel.other,
  selectedId: selectedId,
  showRefresh: showRefresh,
);

/// The person, with no next step unless it is Marie's. [onBack] on a phone,
/// none in the desktop pane.
Widget _details({
  Person? person,
  ImageProvider? photo,
  VoidCallback? onBack,
}) => ContactDetails(
  person: person ?? _sample.first,
  onBack: onBack,
  photo: photo,
  onChoosePhoto: () async {},
  onRemovePhoto: () async {},
  onLoyalty: () {},
  tags: tagsOf((person ?? _sample.first).tagIds, _tags),
  onTags: () {},
  onInvite: () {},
  onStopSharing: () {},
  onAddDate: () {},
  onEditDate: (_) {},
  today: _previewToday,
  model: BusinessModel.other,
  onStatus: (_) {},
  onEdit: (_) {},
  onDelete: () {},
  onLog: () {},
  onMove: (_) {},
  onChangeWorkflow: () {},
  onPause: () {},
  onResume: () {},
  onLaunch: (_) {},
  onMessage: () {},
  onRefresh: () async {},
  workflowName: _samples.name,
  nextStep: person != null
      ? null
      : NextStepCard(
          // As in Figma "Reminders — #217": one late, one later that repeats.
          person: _sample.first,
          tasks: [
            Task(
              id: 'r1',
              title: 'Call back about the diffuser',
              note: null,
              dueOn: DateTime(2026, 9, 27),
              doneOn: null,
              createdAt: DateTime.utc(2026, 9),
              personId: 'p1',
            ),
            Task(
              id: 'r2',
              title: 'Send her the price list',
              note: null,
              dueOn: DateTime(2026, 10, 4),
              doneOn: null,
              createdAt: DateTime.utc(2026, 9),
              personId: 'p1',
              // Repeating (#486): the row shows the repeat icon.
              repeat: (
                every: 1,
                unit: RepeatUnit.month,
                from: DateTime(2026, 9, 4),
                until: null,
                scheduledOn: DateTime(2026, 10, 4),
              ),
            ),
          ],
          progress: OnStep(
            workflow: _samples,
            step: _samples.steps[3],
            index: 4,
            total: 5,
            due: _previewToday,
          ),
          today: _previewToday,
          onTick: (_) {},
          onResume: () {},
          onNotNow: () {},
          onFollowWith: () {},
          onBecameCustomer: () {},
          onTickTask: (_) {},
          onEditTask: (_) {},
          onAddTask: () {},
        ),
);

Widget _app(ThemeData theme, Widget body) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    // The preview is its own app: without the delegates, any component that
    // reads AppLocalizations throws here.
    localizationsDelegates: localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: theme,
    home: Scaffold(body: SafeArea(child: body)),
  );
}
