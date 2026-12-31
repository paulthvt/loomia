import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/router/app_router.dart';
import 'package:loomia/app/router/routes.dart';
import 'package:loomia/app/shell/floating_nav_bar.dart';
import 'package:loomia/core/ui/action_item.dart';
import 'package:loomia/core/ui/labeled_field.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/core/ui/section_header.dart';
import 'package:loomia/core/ui/tick_ring.dart';
import 'package:loomia/features/auth/domain/account.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/calendar/presentation/month_grid.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/phone_contact.dart';
import 'package:loomia/features/contacts/presentation/next_step_section.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/features/goals/domain/month_plan.dart';
import 'package:loomia/features/workflows/domain/progress.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app_harness.dart';
import 'features/auth/fake_auth_repository.dart';
import 'features/calendar/fake_event_repository.dart';
import 'features/contacts/fake_activity_repository.dart';
import 'features/contacts/fake_people_repository.dart';
import 'features/contacts/fake_phone_contacts_repository.dart';
import 'features/goals/fake_goals_repository.dart';
import 'features/messages/fake_message_template_repository.dart';
import 'features/workflows/fake_event_workflow_repository.dart';
import 'features/workflows/fake_workflow_repository.dart';
import 'load_fonts.dart';
import 'sample_book.dart';

/// The tutorials (#692, #695): the real app on the sample book, played scene
/// by scene, each held as long as its narration. Frames go to ffmpeg as they
/// are drawn. Run by tool/video/build.sh, which makes the narration first;
/// skipped otherwise.
void main() {
  setUpAll(loadAppFonts);
  final l10n = lookupAppLocalizations(Locale(_lang.isEmpty ? 'en' : _lang));

  _tutorial('today tutorial', (tester) async {
    Finder ring(String name) => find.descendant(
      of: find.widgetWithText(ActionItem, name),
      matching: find.byType(TickRing),
    );
    await _record(
      tester,
      'today',
      Routes.today,
      (video) => {
        'todayOpen': () async {},
        'todayCard': () async {},
        'todayTick': () async {
          await video.hold(0.8);
          await video.tap(ring('Sarah Martin'));
        },
        'todayClose': () async {},
      },
    );
  });

  _tutorial('follow-up tutorial', (tester) async {
    await _record(
      tester,
      'followUp',
      Routes.contacts,
      (video) => {
        'followUpOpen': () async {
          await video.hold(0.8);
          await video.tap(find.text('Marie Dupont'));
        },
        'followUpLog': () async {
          await video.tap(find.byTooltip(l10n.contactMore).first);
          await video.hold(0.4);
          await video.tap(find.text(l10n.contactLogSomething));
          await video.hold(0.4);
          await video.tap(
            find.widgetWithText(ChoiceChip, l10n.activityKindMessage),
          );
          await video.type(
            find
                .descendant(
                  of: find.byType(Form),
                  matching: find.byType(TextFormField),
                )
                .first,
            _say('Sent her the autumn catalogue'),
          );
        },
        'followUpTask': () async {
          await video.tap(
            find.widgetWithText(SwitchListTile, l10n.logRemindMe),
          );
        },
        'followUpSave': () async {
          await video.hold(0.4);
          await video.tap(
            find.text(
              MaterialLocalizations.of(tester.element(find.byType(Form)))
                  .saveButtonLabel,
            ),
          );
        },
      },
    );
  });
  _tutorial('next step tutorial', (tester) async {
    await _record(
      tester,
      'nextStep',
      Routes.contacts,
      (video) => {
        'stepOpen': () async {
          await video.hold(0.8);
          await video.tap(find.text('Claire Dubois'));
        },
        'stepTick': () async {
          await video.hold(1.2);
          await video.tap(
            find.descendant(
              of: find.byType(NextStepCard),
              matching: find.byType(TickRing),
            ),
          );
        },
        'stepSheet': () async {
          await video.tap(
            find.descendant(
              of: find.byType(NextStepCard),
              matching: find.byType(ActionItem),
            ),
          );
        },
        'stepWorkflow': () async {
          await video.tap(find.text(l10n.stepActionSeeWorkflow));
        },
        'stepClose': () async {},
      },
    );
  });

  _tutorial('message tutorial', (tester) async {
    await _record(
      tester,
      'message',
      Routes.contacts,
      (video) => {
        'msgOpen': () async {
          await video.hold(0.6);
          await video.tap(find.text('Marie Dupont'));
          await video.hold(0.3);
          await video.tap(find.text(l10n.contactMessage).first);
        },
        'msgPick': () async {
          await video.hold(1.5);
          await video.tap(find.text(sampleTemplates(_lang).first.name));
        },
        'msgEdit': () async {
          await video.tap(find.byType(TextField).last);
        },
        'msgSend': () async {
          await video.tap(find.byTooltip(l10n.messageMore));
        },
        'msgClose': () async {},
      },
    );
  });

  _tutorial('know them tutorial', (tester) async {
    Finder save() => find.text(
      MaterialLocalizations.of(tester.element(find.byType(Scaffold).first))
          .saveButtonLabel,
    );
    Finder action(String section, String label) => find.descendant(
      of: find.widgetWithText(SectionHeader, section),
      matching: find.text(label),
    );
    Finder field(String label) => find.descendant(
      of: find.widgetWithText(LabeledField, label),
      matching: find.byType(EditableText),
    );
    await _record(
      tester,
      'knowThem',
      Routes.contacts,
      (video) => {
        'knowOpen': () async {
          await video.hold(1.5);
          await video.tap(find.text('Sarah Martin'));
        },
        'knowTag': () async {
          await video.tap(find.text(l10n.tagsAdd));
          await video.hold(0.5);
          await video.type(find.byType(TextField).last, 'Yoga');
          await video.tap(find.text(l10n.tagsCreate('Yoga')));
          await video.hold(0.5);
          await video.tap(find.text(l10n.tagsDone));
        },
        'knowDate': () async {
          await video.tap(
            action(l10n.contactSectionDates, l10n.contactDatesAdd),
          );
          await video.hold(0.5);
          await video.tap(find.text(l10n.dateBirthday));
          await video.tap(find.text(l10n.dateDayValue(today())));
          await video.hold(0.5);
          await video.tap(find.text('14'));
          await video.tap(
            find.text(
              MaterialLocalizations.of(tester.element(find.text('14')))
                  .okButtonLabel,
            ),
          );
          await video.hold(0.5);
          await video.tap(save().last);
        },
        'knowNotes': () async {
          await video.tap(action(l10n.contactSectionInfo, l10n.contactEdit));
          await video.hold(0.5);
          await video.reveal(field(l10n.factNotes));
          await video.tap(field(l10n.factNotes));
          await video.hold(0.5);
          await video.type(
            field(l10n.factNotes),
            _say('Loves citrus scents. Two kids.'),
          );
          await video.tap(save().last);
        },
        'knowCustomer': () async {
          await video.tap(find.byTooltip(l10n.contactMore).first);
          await video.hold(0.5);
          await video.tap(find.text(moveToLabel(l10n, Stage.customer)));
          await video.hold(0.6);
          await video.tap(
            find.widgetWithText(
              FilledButton,
              moveToLabel(l10n, Stage.customer),
            ),
          );
        },
        'knowClose': () async {},
      },
    );
  });

  _tutorial('workflows tutorial', (tester) async {
    Finder field(String label) => find.descendant(
      of: find.widgetWithText(LabeledField, label),
      matching: find.byType(EditableText),
    );
    await _record(
      tester,
      'workflows',
      Routes.settingsWorkflows,
      (video) => {
        'wfOpen': () async {},
        'wfSteps': () async {
          await video.tap(find.text(sampleWorkflows(_lang).first.name).first);
        },
        'wfAdd': () async {
          await video.hold(0.4);
          await video.tap(find.text(l10n.workflowAddStep));
          await video.hold(0.5);
          await video.type(
            field(l10n.stepLabel),
            _say('Check in after a week'),
          );
          await video.tap(field(l10n.stepDaysAfterPrevious));
          await video.type(field(l10n.stepDaysAfterPrevious), '7');
        },
        'wfMessage': () async {
          await video.tap(find.text(l10n.stepMessageTemplateNone).last);
          await video.hold(0.5);
          await video.tap(find.text(sampleTemplates(_lang).last.name).last);
        },
        'wfSave': () async {
          await video.hold(0.3);
          await video.tap(
            find
                .text(
                  MaterialLocalizations.of(
                    tester.element(find.byType(Scaffold).first),
                  ).saveButtonLabel,
                )
                .last,
          );
        },
      },
    );
  });

  _tutorial('after event tutorial', (tester) async {
    final yesterday = addDays(today(), -1);
    final evening = _say('Product evening');
    await _record(
      tester,
      'afterEvent',
      Routes.calendar,
      events: [
        CalendarEvent(
          id: 'yesterday',
          title: evening,
          startsAt: yesterday.add(const Duration(hours: 19)),
          endsAt: yesterday.add(const Duration(hours: 21)),
          place: 'Studio Lumière, Lyon',
          eventWorkflowId: 'workshop',
          attendees: const [
            Attendee(personId: 'marie'),
            Attendee(personId: 'sarah'),
            Attendee(personId: 'claire'),
          ],
        ),
      ],
      (video) => {
        'evOpen': () async {
          await video.hold(0.6);
          // Yesterday in its own month: the grid repeats day numbers from
          // the months around it.
          await video.tap(
            find.byWidgetPredicate(
              (widget) =>
                  widget is DayCell &&
                  widget.inMonth &&
                  DateUtils.isSameDay(widget.day, yesterday),
            ),
          );
          await video.hold(0.4);
          await video.tap(find.text(evening).last);
        },
        'evChecklist': () async {},
        'evThere': () async {
          await video.tap(find.text(l10n.eventMarkWhoWasThere));
          await video.hold(0.6);
          await video.tap(find.text('Claire Dubois').last);
        },
        'evDone': () async {
          await video.tap(find.text(l10n.eventMarkDone(2)));
        },
        'evThank': () async {
          await video.hold(0.4);
          await video.tap(
            find.byTooltip(
              l10n.eventStepTick(_say('Send a thank-you and the notes')),
            ),
          );
        },
      },
    );
  });

  _tutorial('change workflow tutorial', (tester) async {
    await _record(
      tester,
      'changeWorkflow',
      Routes.contacts,
      (video) => {
        'stOpen': () async {
          await video.hold(0.8);
          await video.tap(find.text('Thomas Petit'));
        },
        'stStatus': () async {
          await video.hold(1.5);
          await video.tap(find.text(l10n.statusThinking));
        },
        'stChange': () async {
          await video.tap(find.byTooltip(l10n.contactMore).first);
          await video.hold(0.5);
          await video.tap(find.text(l10n.contactChangeWorkflow));
        },
        'stPick': () async {
          await video.hold(0.6);
          await video.tap(
            find.widgetWithText(
              RadioListTile<String>,
              sampleWorkflows(_lang).first.name,
            ),
          );
          await video.hold(0.4);
          await video.tap(find.byType(FilledButton).last);
        },
        'stClose': () async {},
      },
    );
  });

  _tutorial('import tutorial', (tester) async {
    await _record(
      tester,
      'import',
      Routes.contacts,
      // Reserved by ARCEP for fiction, as in the sample book; Marie is
      // already in Loomia.
      phone: [
        (
          name: 'Inès Garnier',
          phone: '06 39 98 22 11',
          email: null,
          photo: null,
        ),
        (
          name: 'Julien Robert',
          phone: '06 39 98 33 22',
          email: null,
          photo: null,
        ),
        (
          name: 'Marie Dupont',
          phone: '06 39 98 12 34',
          email: null,
          photo: null,
        ),
        (
          name: 'Nadia Lefèvre',
          phone: null,
          email: 'nadia@example.com',
          photo: null,
        ),
        (
          name: 'Paul Mercier',
          phone: '06 39 98 55 66',
          email: null,
          photo: null,
        ),
      ],
      (video) => {
        'imOpen': () async {
          await video.hold(0.8);
          await video.tap(find.byTooltip(l10n.contactsImport));
        },
        'imPick': () async {
          await video.hold(0.6);
          for (final name in [
            'Inès Garnier',
            'Julien Robert',
            'Nadia Lefèvre',
          ]) {
            await video.tap(find.text(name));
          }
        },
        'imStage': () async {
          await video.tap(find.text(l10n.importAction(3)));
          await video.hold(0.6);
          await video.tap(find.widgetWithText(ChoiceChip, l10n.stageProspect));
          if (!tester
              .widget<SwitchListTile>(find.byType(SwitchListTile))
              .value) {
            await video.tap(find.byType(SwitchListTile));
          }
          await video.tap(
            find.widgetWithText(FilledButton, l10n.importConfirm),
          );
        },
        'imClose': () async {},
      },
    );
  });

  _tutorial('plan event tutorial', (tester) async {
    final day = addDays(today(), 3);
    Finder field(String label) => find.descendant(
      of: find.widgetWithText(LabeledField, label),
      matching: find.byType(EditableText),
    );
    await _record(
      tester,
      'planEvent',
      Routes.calendar,
      (video) => {
        'plOpen': () async {
          await video.hold(0.6);
          await video.tap(
            find.byWidgetPredicate(
              (widget) =>
                  widget is DayCell &&
                  widget.inMonth &&
                  DateUtils.isSameDay(widget.day, day),
            ),
          );
          await video.hold(0.4);
          await video.tap(find.text(l10n.calendarAdd).last);
          await video.hold(0.5);
          await video.tap(find.text(l10n.calendarAddEvent));
        },
        'plType': () async {
          await video.hold(0.5);
          await video.type(field(l10n.eventTitle), _say('Autumn workshop'));
          await video.tap(find.text(l10n.eventTypeNone).last);
          await video.hold(0.5);
          await video.tap(
            find.text(sampleEventWorkflows(_lang).first.name).last,
          );
        },
        'plPeople': () async {
          await video.tap(find.text(l10n.peoplePickerTitle).last);
          await video.hold(0.5);
          await video.tap(find.text(l10n.contactsFilterProspects).last);
          await video.hold(0.6);
          for (final name in [
            'Claire Dubois',
            'Marie Dupont',
            'Sarah Martin',
          ]) {
            await video.tap(find.text(name).last);
          }
          await video.hold(0.3);
          await video.tap(find.text(l10n.peoplePickerAdd(3)));
        },
        'plSave': () async {
          await video.hold(0.4);
          await video.tap(
            find
                .text(
                  MaterialLocalizations.of(
                    tester.element(find.byType(Scaffold).first),
                  ).saveButtonLabel,
                )
                .last,
          );
          await video.hold(0.6);
          await video.tap(find.text(_say('Autumn workshop')).last);
        },
      },
    );
  });

  _tutorial('tasks tutorial', (tester) async {
    final task = _say('Bring Lucas his refill');
    Finder field(String label) => find.descendant(
      of: find.widgetWithText(LabeledField, label),
      matching: find.byType(EditableText),
    );
    await _record(
      tester,
      'tasks',
      Routes.today,
      (video) => {
        'tkOpen': () async {
          await video.hold(0.8);
          await video.tap(find.byTooltip(l10n.taskNewTitle));
        },
        'tkWhat': () async {
          await video.hold(0.5);
          await video.type(field(l10n.taskTitle), task);
          await video.tap(find.text(l10n.taskAboutNobody));
          await video.hold(0.6);
          await video.tap(find.text('Lucas Martin').last);
        },
        'tkDay': () async {
          await video.hold(0.4);
          await video.reveal(find.text(l10n.reminderTomorrow));
          await video.tap(find.text(l10n.reminderTomorrow));
        },
        'tkSave': () async {
          await video.hold(0.4);
          await video.tap(
            find
                .text(
                  MaterialLocalizations.of(
                    tester.element(find.byType(Scaffold).first),
                  ).saveButtonLabel,
                )
                .last,
          );
          await video.hold(0.6);
          await video.tap(
            find.descendant(
              of: find.byType(FloatingNavBar),
              matching: find.bySemanticsLabel(l10n.navCalendar),
            ),
          );
          await video.hold(0.4);
          final tomorrow = addDays(today(), 1);
          await video.tap(
            find.byWidgetPredicate(
              (widget) =>
                  widget is DayCell &&
                  widget.inMonth &&
                  DateUtils.isSameDay(widget.day, tomorrow),
            ),
          );
          await video.hold(0.4);
          // A task about someone sits under People, folded on a later day.
          await video.tap(find.text(l10n.todayCatchUpShow));
          await video.hold(0.4);
          await video.reveal(find.text(task));
        },
        'tkTick': () async {
          // A later day has no tick: done early goes through Lucas's page.
          await video.tap(find.text(task));
          await video.hold(0.6);
          await video.tap(find.byTooltip(l10n.nextStepMarkDone(task)));
        },
      },
    );
  });

  // November 3: October is over, so it closes, then November is planned.
  _tutorial('goals tutorial', on: DateTime(2026, 11, 3, 9, 30), (tester) async {
    Finder field(String label) => find.descendant(
      of: find.widgetWithText(LabeledField, label),
      matching: find.byType(EditableText),
    );
    final october = DateTime(2026, 10);
    await _record(
      tester,
      'goals',
      Routes.goals,
      goals: FakeGoalsRepository(
        plans: [
          MonthPlan(
            month: october,
            ownVolumeTarget: 1500,
            prospectsTarget: 8,
            customersTarget: 3,
            teamMembersTarget: 1,
            loyaltyTarget: 4,
          ),
        ],
        progressValue: const Progress(
          ownVolume: 1620,
          prospects: 9,
          customers: 2,
          teamMembers: 1,
          loyalty: 4,
        ),
        forecastValue: 5,
        // Three days into November.
        progressOf: {
          DateTime(2026, 11): const Progress(
            ownVolume: 140,
            prospects: 1,
            customers: 0,
            teamMembers: 0,
            loyalty: 1,
          ),
        },
      ),
      (video) => {
        'glOpen': () async {
          await video.hold(0.8);
          await video.tap(find.text(l10n.ritualStart));
        },
        'glResults': () async {
          await video.hold(1);
        },
        'glNumbers': () async {
          await video.reveal(field(l10n.planTeamVolume('other')));
          await video.tap(field(l10n.planTeamVolume('other')));
          await video.type(field(l10n.planTeamVolume('other')), '4200');
          await video.reveal(find.text(l10n.closeNext));
          await video.tap(find.text(l10n.closeNext));
        },
        'glReview': () async {
          await video.hold(1.2);
          await video.tap(find.text(l10n.reviewPlan(DateTime(2026, 11))));
        },
        'glPlan': () async {
          await video.hold(0.8);
          await video.tap(field(l10n.goalNewProspects));
          await tester.enterText(field(l10n.goalNewProspects), '');
          await video.type(field(l10n.goalNewProspects), '12');
        },
        'glSave': () async {
          final save = find.text(
            MaterialLocalizations.of(
              tester.element(find.byType(Scaffold).first),
            ).saveButtonLabel,
          );
          await video.reveal(save);
          await video.tap(save);
        },
      },
    );
  });

  _tutorial('team tutorial', (tester) async {
    Finder row(String name) => find.widgetWithText(ActionItem, name).last;
    await _record(
      tester,
      'team',
      Routes.contacts,
      (video) => {
        'tmTeam': () async {
          await video.hold(0.8);
          await video.tap(find.text(l10n.contactsFilterTeam).last);
        },
        'tmCatchUp': () async {
          await video.hold(0.4);
          await video.tap(
            find.descendant(
              of: find.byType(FloatingNavBar),
              matching: find.bySemanticsLabel(l10n.navToday),
            ),
          );
          await video.hold(0.6);
          await video.reveal(find.text(l10n.teamSectionCheckIn));
          // Folded under the follow-ups: one tap opens it.
          await video.tap(find.text(l10n.todayCatchUpShow).last);
          await video.hold(0.4);
          await video.reveal(row('Bruno Keller'));
        },
        'tmLog': () async {
          await video.tap(
            find.descendant(
              of: row('Hélène Bernard'),
              matching: find.byTooltip(l10n.contactLogSomething),
            ),
          );
          await video.hold(0.5);
          await video.tap(
            find.widgetWithText(ChoiceChip, l10n.activityKindCall),
          );
          await video.type(
            find
                .descendant(
                  of: find.byType(Form),
                  matching: find.byType(TextFormField),
                )
                .first,
            _say('Welcomed her to the team'),
          );
        },
        'tmSave': () async {
          await video.hold(0.4);
          await video.tap(
            find.text(
              MaterialLocalizations.of(tester.element(find.byType(Form)))
                  .saveButtonLabel,
            ),
          );
          await video.hold(0.6);
        },
        'tmNotNow': () async {
          await video.tap(
            find.byTooltip(l10n.actionMoreFor('Bruno Keller')).last,
          );
          await video.hold(0.5);
          await video.tap(find.text(l10n.todayCatchUpNotNow).last);
        },
      },
    );
  });

  _tutorial('add someone tutorial', (tester) async {
    Finder field(String label) => find.descendant(
      of: find.widgetWithText(LabeledField, label),
      matching: find.byType(TextFormField),
    );
    await _record(
      tester,
      'addSomeone',
      Routes.contacts,
      (video) => {
        'addOpen': () async {
          await video.hold(0.8);
          await video.tap(find.byTooltip(l10n.createPerson).first);
        },
        'addName': () async {
          await video.type(field(l10n.addPersonName), 'Julie Moreau');
          await video.tap(field(l10n.addPersonReach));
          // Reserved by ARCEP for fiction, as in the sample book.
          await video.type(field(l10n.addPersonReach), '06 39 98 45 67');
        },
        'addStage': () async {
          await video.tap(find.widgetWithText(ChoiceChip, l10n.stageProspect));
        },
        'addSave': () async {
          await video.tap(
            find.widgetWithText(
              FilledButton,
              MaterialLocalizations.of(tester.element(find.byType(Form)))
                  .saveButtonLabel,
            ),
          );
        },
      },
    );
  });
}

/// Plays [scenes] on the app opened at [path], each held as long as its
/// line, and writes `build/video/<lang>/<name>/`: screen.mp4 and
/// timeline.json, when each scene starts.
Future<void> _record(
  WidgetTester tester,
  String name,
  String path,
  Map<String, Future<void> Function()> Function(_Video video) scenes, {
  List<CalendarEvent> events = const [],
  List<PhoneContact> phone = const [],
  FakeGoalsRepository? goals,
}) async {
  const lang = 'build/video/$_lang';
  final dir = '$lang/$name';
  final durations = (jsonDecode(
    File('$lang/durations.json').readAsStringSync(),
  ) as Map).cast<String, num>();
  final activities = FakeActivityRepository(sampleHistory(_lang));
  final container = await pumpLoomia(
    tester,
    size: _size,
    pixelRatio: _ratio,
    people: FakePeopleRepository(sampleBook(_lang))
      ..activities = activities
      ..addedOn = today(),
    activities: activities,
    events: FakeEventRepository([...sampleEvents(_lang), ...events]),
    workflows: FakeWorkflowRepository(sampleWorkflows(_lang)),
    messageTemplates: FakeMessageTemplateRepository(sampleTemplates(_lang)),
    phoneContacts: FakePhoneContactsRepository(phone),
    eventWorkflows: FakeEventWorkflowRepository(sampleEventWorkflows(_lang)),
    goals: goals,
    auth: FakeAuthRepository()
      ..session = true
      ..account = const Account(
        firstName: 'Pauline',
        email: 'pauline@example.com',
        locale: _lang,
        appearance: Appearance.light,
      ),
  );
  container.read(routerProvider).go(path);
  await tester.pumpAndSettle();
  Directory(dir).createSync(recursive: true);
  final video = await _Video.start(tester, '$dir/screen.mp4');
  final timeline = <String, double>{};
  for (final MapEntry(key: key, value: act) in scenes(video).entries) {
    final start = video.seconds;
    timeline[key] = start;
    await act();
    await video.hold(start + durations[key]! + _gap - video.seconds);
  }
  await video.finish();
  File('$dir/timeline.json').writeAsStringSync(jsonEncode(timeline));
}

/// What the user types in a video, in its language.
String _say(String english) => switch (_lang) {
  'fr' => const {
    'Sent her the autumn catalogue': 'Catalogue d’automne envoyé',
    'Loves citrus scents. Two kids.':
        'Adore les senteurs d’agrumes. Deux enfants.',
    'Product evening': 'Soirée découverte',
    'Send a thank-you and the notes': 'Envoyer un merci et les notes',
    'Check in after a week': 'Prendre des nouvelles après une semaine',
    'Autumn workshop': 'Atelier d’automne',
    'Bring Lucas his refill': 'Apporter sa recharge à Lucas',
    'Welcomed her to the team': 'Accueillie dans l’équipe',
  }[english]!,
  _ => english,
};

const _lang = String.fromEnvironment('VIDEO');

/// The day every video is recorded on, whatever day it is rebuilt (#707): a
/// Wednesday mid-month, in the morning, so no month boundary or month-end
/// card shows. Autumn, as the sample copy (the autumn catalogue).
final _day = DateTime(2026, 10, 14, 9, 30);

/// A tutorial's test, on [_day]. Skipped unless VIDEO names a language.
void _tutorial(String description, WidgetTesterCallback body, {DateTime? on}) =>
    testWidgets(
      description,
      skip: _lang.isEmpty,
      (tester) => withClock(Clock.fixed(on ?? _day), () => body(tester)),
    );
const _size = Size(440, 956);
const _ratio = 2.0;
const _fps = 30;

/// Silence after each line, before the next scene.
const _gap = 0.7;

/// Frames for the finger to fade in or out, and for a tap's ripple.
const _fade = 5;
const _ripple = 11;

/// The frames, piped to ffmpeg as raw RGBA, with a finger drawn where a tap
/// lands.
class _Video {
  _Video(this.tester, this.ffmpeg);

  final WidgetTester tester;
  final Process ffmpeg;
  int frames = 0;

  /// Where the finger is, and the frame it has faded out by: a tap soon
  /// after glides there from here instead of popping up.
  Offset? _finger;
  int _fingerUntil = 0;
  int _fingerFrom = 0;
  bool _pressed = false;

  /// Where each tap landed, and when: a ring that grows and fades.
  final _ripples = <(Offset, int)>[];

  double get seconds => frames / _fps;

  static Future<_Video> start(WidgetTester tester, String path) async {
    final size = _size * _ratio;
    final ffmpeg = (await tester.runAsync(() async {
      final process = await Process.start('ffmpeg', [
        '-loglevel',
        'error',
        '-y',
        '-f',
        'rawvideo',
        '-pix_fmt',
        'rgba',
        '-s',
        '${size.width.toInt()}x${size.height.toInt()}',
        '-r',
        '$_fps',
        '-i',
        '-',
        '-c:v',
        'libx264',
        '-pix_fmt',
        'yuv420p',
        '-crf',
        '18',
        path,
      ]);
      process.stderr.listen(stderr.add);
      return process;
    }))!;
    return _Video(tester, ffmpeg);
  }

  Future<void> frame() async {
    await tester.pump(const Duration(microseconds: 1000000 ~/ _fps));
    final finger = frames < _fingerUntil ? _finger : null;
    // Fades in over a few frames, and out over the last few.
    final shown = finger == null
        ? 0.0
        : [
            (frames - _fingerFrom + 1) / _fade,
            (_fingerUntil - frames) / _fade,
            1.0,
          ].reduce(math.min);
    final radius = (_pressed ? 18.0 : 22.0) * _ratio;
    _ripples.removeWhere((ripple) => frames - ripple.$2 >= _ripple);
    final ripples = [
      for (final (at, from) in _ripples) (at, (frames - from) / _ripple),
    ];
    await tester.runAsync(() async {
      final screen = await captureImage(
        find.byType(MaterialApp).evaluate().single,
      );
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..drawImage(screen, Offset.zero, Paint());
      for (final (at, t) in ripples) {
        _ring(canvas, at * _ratio, (22 + 26 * t) * _ratio, 1 - t);
      }
      if (finger != null) {
        // White with a dark rim: seen on the gradient and on white cards.
        canvas
          ..drawCircle(
            finger * _ratio,
            radius,
            Paint()..color = Color.fromRGBO(255, 255, 255, 0.55 * shown),
          )
          ..drawCircle(
            finger * _ratio,
            radius,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2 * _ratio
              ..color = Color.fromRGBO(32, 27, 22, 0.55 * shown),
          );
      }
      final image = await recorder.endRecording().toImage(
        screen.width,
        screen.height,
      );
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      ffmpeg.stdin.add(bytes!.buffer.asUint8List());
      await ffmpeg.stdin.flush();
    });
    frames++;
  }

  Future<void> hold(double seconds) async {
    for (var i = 0; i < seconds * _fps; i++) {
      await frame();
    }
  }

  /// The finger glides to [target] (or shows there, after a pause),
  /// rests, presses, and lifts with a ripple.
  Future<void> tap(Finder target) async {
    final to = tester.getCenter(target);
    final from = frames < _fingerUntil ? _finger : null;
    if (from == null) {
      _fingerFrom = frames;
      _finger = to;
      _fingerUntil = 1 << 30;
    } else {
      _fingerUntil = 1 << 30;
      final steps = (0.45 * _fps).round();
      for (var i = 1; i <= steps; i++) {
        _finger = Offset.lerp(from, to, Curves.easeInOut.transform(i / steps));
        await frame();
      }
    }
    await hold(0.4);
    _pressed = true;
    await hold(0.1);
    await tester.tap(target);
    _pressed = false;
    _ripples.add((to, frames));
    _fingerUntil = frames + (0.5 * _fps).round();
  }

  /// Scrolls [target] into view, as a finger would.
  Future<void> reveal(Finder target) async {
    // Not built yet, further down a long list: down to its end first.
    if (target.evaluate().isEmpty) {
      final list = tester
          .stateList<ScrollableState>(find.byType(Scrollable))
          .firstWhere((state) => state.position.axis == Axis.vertical);
      unawaited(
        list.position.animateTo(
          list.position.maxScrollExtent,
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeInOut,
        ),
      );
      await hold(1);
    }
    unawaited(
      Scrollable.ensureVisible(
        tester.element(target),
        alignment: 0.4,
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeInOut,
      ),
    );
    await hold(0.8);
  }

  /// Types [text] into [field] a few letters a frame, as a person would.
  Future<void> type(Finder field, String text) async {
    for (var i = 2; i < text.length; i += 2) {
      await tester.enterText(field, text.substring(0, i));
      await frame();
    }
    await tester.enterText(field, text);
    await hold(0.3);
  }

  static void _ring(Canvas canvas, Offset at, double radius, double alpha) {
    canvas
      ..drawCircle(
        at,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4 * _ratio
          ..color = Color.fromRGBO(255, 255, 255, 0.7 * alpha),
      )
      ..drawCircle(
        at,
        radius + 2 * _ratio,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 * _ratio
          ..color = Color.fromRGBO(32, 27, 22, 0.35 * alpha),
      );
  }

  Future<void> finish() async {
    await tester.runAsync(() async {
      await ffmpeg.stdin.close();
      if (await ffmpeg.exitCode != 0) throw StateError('ffmpeg failed');
    });
  }
}
