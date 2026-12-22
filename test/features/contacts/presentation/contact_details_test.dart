import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/business_model/business_model.dart';
import 'package:loomia/core/ui/avatar_control.dart';
import 'package:loomia/core/ui/hero_panel.dart';
import 'package:loomia/core/ui/section_header.dart';
import 'package:loomia/core/ui/sprout_icon.dart';
import 'package:loomia/core/ui/status_bar_scrim.dart';
import 'package:loomia/core/ui/tag_chip.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/contacts/domain/tag.dart';
import 'package:loomia/features/contacts/presentation/contact_details.dart';
import 'package:loomia/features/contacts/presentation/edit_person_form.dart';
import 'package:loomia/features/goals/domain/month_plan.dart';
import 'package:loomia/features/sharing/domain/invite_code.dart';
import 'package:loomia/features/sharing/domain/share_item.dart';
import 'package:loomia/features/sharing/domain/shared_goals.dart';
import 'package:loomia/features/sharing/presentation/contact_sharing_controller.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

Person _person({
  String name = 'Marie Dupont',
  Stage stage = Stage.prospect,
  ProspectStatus? status,
  String? phone,
  String? email,
  String? instagram,
  String? needs,
  String? bio,
  String? ownGoal,
  String? stuckOn,
  DateTime? pausedAt,
  String? photoPath,
  DateTime? loyaltySince,
  int? loyaltyDay,
  List<PersonDate> dates = const [],
}) => Person(
  dates: dates,
  loyaltyDay: loyaltyDay,
  id: 'p1',
  name: name,
  stage: stage,
  stageSince: DateTime.utc(2026, 3, 4),
  prospectStatus: status,
  phone: phone,
  email: email,
  instagram: instagram,
  needs: needs,
  bio: bio,
  ownGoal: ownGoal,
  stuckOn: stuckOn,
  pausedAt: pausedAt,
  photoPath: photoPath,
  loyaltySince: loyaltySince,
);

class _Calls {
  var tagSheets = 0;
  final statuses = <ProspectStatus?>[];
  final launched = <Uri>[];
  final edits = <EditPart>[];
  var deletes = 0;
  var logs = 0;
  final moves = <Stage>[];
  var workflowChanges = 0;
  var pauses = 0;
  var resumes = 0;
  var photoChoices = 0;
  var photoRemovals = 0;
  var loyalty = 0;
  var invites = 0;
  var stops = 0;
  var messages = 0;
  var dateAdds = 0;
  final dateEdits = <PersonDate>[];
}

Future<_Calls> _pump(
  WidgetTester tester,
  Person person, {
  Size size = const Size(800, 600),
  String? workflowName,
  BusinessModel model = BusinessModel.other,
  List<Tag> tags = const [],
  ContactSharing? sharing,
  bool scrim = false,
  Future<void> Function()? onChoosePhoto,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = _Calls();
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.light,
      home: Scaffold(
        body: _MaybeScrim(
          scrim: scrim,
          child: ContactDetails(
            person: person,
            model: model,
            onStatus: calls.statuses.add,
            onEdit: calls.edits.add,
            onDelete: () => calls.deletes++,
            onLog: () => calls.logs++,
            onMove: calls.moves.add,
            onLaunch: calls.launched.add,
            onMessage: () => calls.messages++,
            onRefresh: () async {},
            onChangeWorkflow: () => calls.workflowChanges++,
            onPause: () => calls.pauses++,
            onResume: () => calls.resumes++,
            onChoosePhoto: onChoosePhoto ?? () async => calls.photoChoices++,
            onRemovePhoto: () async => calls.photoRemovals++,
            onLoyalty: () => calls.loyalty++,
            tags: tags,
            onTags: () => calls.tagSheets++,
            workflowName: workflowName,
            sharing: sharing,
            onInvite: () => calls.invites++,
            onStopSharing: () => calls.stops++,
            onAddDate: () => calls.dateAdds++,
            onEditDate: calls.dateEdits.add,
            today: DateTime(2026, 12, 19),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return calls;
}

/// The page's StatusBarScrim, when the test asks for it.
class _MaybeScrim extends StatelessWidget {
  const _MaybeScrim({required this.scrim, required this.child});

  final bool scrim;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      scrim ? StatusBarScrim(child: child) : child;
}

bool _frosted(WidgetTester tester) => tester
    .widgetList<BackdropFilter>(find.byType(BackdropFilter))
    .any((filter) => filter.enabled);

void main() {
  group('tags', () {
    testWidgets('none: Add tag opens the sheet', (tester) async {
      final calls = await _pump(tester, _person());
      expect(find.byType(TagChip), findsNothing);
      await tester.tap(find.text('Add tag'));
      expect(calls.tagSheets, 1);
    });

    testWidgets('some: their chips, then the edit action', (tester) async {
      final calls = await _pump(
        tester,
        _person(),
        tags: const [
          Tag(id: 'l', name: 'Lyon', color: TagColor.sage),
          Tag(id: 's', name: 'Sleep', color: TagColor.sky),
        ],
      );
      expect(find.text('Lyon'), findsOneWidget);
      expect(find.text('Sleep'), findsOneWidget);
      expect(find.text('Add tag'), findsNothing);
      await tester.tap(find.byTooltip('Edit tags'));
      await tester.tap(find.text('Lyon'));
      expect(calls.tagSheets, 2);
    });
  });

  testWidgets('the header says the stage and since when', (tester) async {
    await _pump(tester, _person());

    expect(find.text('Marie Dupont'), findsOneWidget);
    expect(find.text('Prospect since March 2026'), findsOneWidget);
  });

  testWidgets('the hero stage chip leads with the stage glyph, onHero', (
    tester,
  ) async {
    for (final (stage, glyph, label) in [
      (Stage.prospect, find.byType(SproutIcon), 'Prospect'),
      (Stage.customer, find.byIcon(Icons.shopping_bag_outlined), 'Customer'),
    ]) {
      await _pump(tester, _person(stage: stage));
      final chip = find
          .ancestor(of: find.text(label), matching: find.byType(Row))
          .first;
      final icon = find.descendant(of: chip, matching: glyph);
      expect(icon, findsOneWidget);
      final context = tester.element(icon);
      expect(IconTheme.of(context).color, LoomiaColors.of(context).onHero);
    }
  });

  group('the LRP line', () {
    final thisYear = DateTime.now().year;

    testWidgets('a customer with one: since when, and it opens the sheet', (
      tester,
    ) async {
      final calls = await _pump(
        tester,
        _person(stage: Stage.customer, loyaltySince: DateTime(thisYear, 10, 2)),
        model: BusinessModel.doterra,
      );

      expect(find.text('LRP · Since Oct 2'), findsOneWidget);
      await tester.tap(find.text('LRP · Since Oct 2'));
      expect(calls.loyalty, 1);
    });

    testWidgets('with its renewal day', (tester) async {
      await _pump(
        tester,
        _person(
          stage: Stage.customer,
          loyaltySince: DateTime(thisYear, 10, 2),
          loyaltyDay: 15,
        ),
        model: BusinessModel.doterra,
      );

      expect(find.text('LRP · Since Oct 2 · renews on day 15'), findsOneWidget);
    });

    testWidgets('an earlier year says the year', (tester) async {
      await _pump(
        tester,
        _person(stage: Stage.team, loyaltySince: DateTime(2024, 10, 2)),
        model: BusinessModel.doterra,
      );

      expect(find.text('LRP · Since Oct 2, 2024'), findsOneWidget);
    });

    testWidgets('a team member without one reads None, in the model words', (
      tester,
    ) async {
      await _pump(tester, _person(stage: Stage.team));

      expect(find.text('Loyalty orders · None'), findsOneWidget);
    });

    testWidgets('a prospect has no LRP line', (tester) async {
      await _pump(tester, _person(), model: BusinessModel.doterra);

      expect(find.textContaining('LRP'), findsNothing);
    });
  });

  testWidgets('no photo: the avatar offers Choose photo only', (tester) async {
    final calls = await _pump(tester, _person());

    await tester.tap(find.byType(AvatarControl));
    await tester.pumpAndSettle();
    expect(find.text('Remove photo'), findsNothing);
    await tester.tap(find.text('Choose photo'));
    await tester.pumpAndSettle();

    expect(calls.photoChoices, 1);
  });

  testWidgets('a rotation keeps a pending photo save locked (#666)', (
    tester,
  ) async {
    final save = Completer<void>();
    await _pump(
      tester,
      _person(),
      size: const Size(700, 900),
      onChoosePhoto: () => save.future,
    );
    await tester.tap(find.byType(AvatarControl));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose photo'));
    await tester.pump(const Duration(milliseconds: 500));

    tester.view.physicalSize = const Size(390, 900);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byType(AvatarControl), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Choose photo'), findsNothing);

    save.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('a photo: Remove photo too', (tester) async {
    final calls = await _pump(tester, _person(photoPath: 'u1/abc'));

    await tester.tap(find.byType(AvatarControl));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove photo'));
    await tester.pumpAndSettle();

    expect(calls.photoRemovals, 1);
  });

  testWidgets('a status chip saves it; tapping it again clears it', (
    tester,
  ) async {
    final calls = await _pump(
      tester,
      _person(status: ProspectStatus.interested),
    );

    await tester.tap(find.widgetWithText(ChoiceChip, 'Thinking about it'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Interested'));

    expect(calls.statuses, [ProspectStatus.thinking, null]);
  });

  testWidgets('customers have no status chips', (tester) async {
    await _pump(tester, _person(stage: Stage.customer));

    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('Where it stands'), findsNothing);
  });

  testWidgets('no channel: Message (to copy), no Call', (tester) async {
    final calls = await _pump(tester, _person());

    expect(find.text('Call'), findsNothing);
    await tester.tap(find.text('Message'));
    expect(calls.messages, 1);
  });

  testWidgets('Message and Call sit in the identity hero', (tester) async {
    await _pump(tester, _person(phone: '06 12 34 56 78'));

    for (final label in ['Message', 'Call']) {
      expect(
        find.descendant(of: find.byType(HeroPanel), matching: find.text(label)),
        findsOneWidget,
      );
    }
  });

  testWidgets('long contact name wraps in the identity hero', (tester) async {
    const name = 'Marie-Antoinette Dupont de la Villeneuve';
    expect(name.length, 40);
    await _pump(
      tester,
      _person(name: name, phone: '06 12 34 56 78'),
      size: const Size(390, 844),
    );

    expect(tester.takeException(), isNull);
    expect(
      find.descendant(of: find.byType(HeroPanel), matching: find.text(name)),
      findsOneWidget,
    );
  });

  testWidgets('a phone gives Call; Message opens the message sheet', (
    tester,
  ) async {
    final calls = await _pump(tester, _person(phone: '06 12 34 56 78'));

    await tester.tap(find.text('Call'));
    await tester.tap(find.text('Message'));

    expect(calls.launched, [Uri(scheme: 'tel', path: '0612345678')]);
    expect(calls.messages, 1);
  });

  testWidgets('Instagram only: Message, no Call', (tester) async {
    final calls = await _pump(tester, _person(instagram: 'marie.d'));

    expect(find.text('Call'), findsNothing);
    await tester.tap(find.text('Message'));

    expect(calls.messages, 1);
    expect(calls.launched, isEmpty);
  });

  testWidgets('an email opens the mail app', (tester) async {
    final calls = await _pump(tester, _person(email: 'marie@example.com'));

    await tester.ensureVisible(find.text('marie@example.com'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('marie@example.com'));

    expect(calls.launched, [Uri(scheme: 'mailto', path: 'marie@example.com')]);
  });

  testWidgets('filled facts only', (tester) async {
    await _pump(tester, _person());
    expect(find.text('Nothing yet.'), findsOneWidget);

    await _pump(tester, _person(needs: 'Sleep, stress'));
    expect(find.text('Nothing yet.'), findsNothing);
    expect(find.text('Concerns'), findsOneWidget);
    expect(find.text('Sleep, stress'), findsOneWidget);
    expect(find.text('Phone'), findsNothing);
  });

  testWidgets('the bio comes first in Info (#430)', (tester) async {
    await _pump(
      tester,
      _person(bio: '34, two kids, nurse', needs: 'Sleep', phone: '06 12'),
    );

    expect(find.text('Bio'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Bio')).dy,
      lessThan(tester.getTopLeft(find.text('Concerns')).dy),
    );
  });

  group('dates', () {
    const birthday = PersonDate(
      id: 'd1',
      kind: DateKind.birthday,
      month: 3,
      day: 12,
      year: 1986,
      remindAhead: 3,
      updatedAt: '2026-12-01T00:00:00Z',
    );
    const wedding = PersonDate(
      id: 'd2',
      kind: DateKind.custom,
      label: 'Wedding',
      month: 6,
      day: 15,
      year: 2012,
      updatedAt: '2026-12-01T00:00:00Z',
    );

    testWidgets('after Bio: the age they turn, the reminder; a tap edits', (
      tester,
    ) async {
      final calls = await _pump(
        tester,
        _person(bio: 'Nurse', needs: 'Sleep', dates: [birthday]),
      );

      expect(find.text('Birthday'), findsOneWidget);
      // Next on 12 March 2027.
      expect(find.text('March 12 · turns 41'), findsOneWidget);
      expect(find.text('3 days before'), findsOneWidget);
      expect(find.text('Birthdays and dates to remember'), findsNothing);
      final y = tester.getTopLeft;
      // Their own section, above Info (#685).
      expect(y(find.text('Dates')).dy, lessThan(y(find.text('Birthday')).dy));
      expect(y(find.text('Birthday')).dy, lessThan(y(find.text('Info')).dy));
      expect(y(find.text('Info')).dy, lessThan(y(find.text('Nurse')).dy));

      await tester.tap(find.text('March 12 · turns 41'));
      expect(calls.dateEdits, [birthday]);
    });

    testWidgets('none yet: what the section is for; Add opens the sheet', (
      tester,
    ) async {
      final calls = await _pump(tester, _person(bio: 'Nurse'));

      expect(find.text('Birthdays and dates to remember'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(SectionHeader, 'Dates'),
          matching: find.text('Add'),
        ),
      );
      expect(calls.dateAdds, 1);
    });

    testWidgets('a named date counts years; no reminder, nothing shown', (
      tester,
    ) async {
      await _pump(tester, _person(dates: [wedding]));

      expect(find.text('Wedding'), findsOneWidget);
      expect(find.text('June 15 · 15 years'), findsOneWidget);
      expect(find.byIcon(Icons.notifications_rounded), findsNothing);
    });
  });

  testWidgets('a team member: what they are aiming for, filled facts only', (
    tester,
  ) async {
    await _pump(
      tester,
      _person(
        stage: Stage.team,
        ownGoal: 'Pay for the holidays',
        stuckOn: 'Talking about it',
      ),
    );

    expect(find.text('What they are aiming for'), findsOneWidget);
    expect(find.text('Their own goal'), findsOneWidget);
    expect(find.text('Pay for the holidays'), findsOneWidget);
    expect(find.text('Where they are stuck'), findsOneWidget);
    expect(find.text('Their why'), findsNothing);
    // Above their dates and what you know.
    expect(
      tester.getTopLeft(find.text('What they are aiming for')).dy,
      lessThan(tester.getTopLeft(find.text('Dates')).dy),
    );
  });

  testWidgets('a team member with no profile yet still gets the section', (
    tester,
  ) async {
    final calls = await _pump(tester, _person(stage: Stage.team));

    expect(find.text('What they are aiming for'), findsOneWidget);
    // Their aims and Info, both empty.
    expect(find.text('Nothing yet.'), findsNWidgets(2));
    await tester.tap(find.text('Edit').first);
    await tester.tap(find.text('Edit').last);
    // Each section edits its own facts.
    expect(calls.edits, [EditPart.aims, EditPart.facts]);
  });

  Person member({
    Stage stage = Stage.team,
    String? currentLevel = 'Executive',
    DateTime? by,
    double? volume = 100,
  }) => Person(
    id: 'p1',
    name: 'Claire Martin',
    stage: stage,
    stageSince: DateTime.utc(2026, 3, 4),
    why: 'More time with my kids',
    ownGoal: 'Pay for the holidays',
    currentLevel: currentLevel,
    targetLevel: 'Elite',
    targetLevelBy: by,
    monthlyVolumeTarget: volume,
  );

  testWidgets('dōTERRA: rank now, aiming for by a month, PV each month', (
    tester,
  ) async {
    await _pump(
      tester,
      member(by: DateTime(2027, 3)),
      model: BusinessModel.doterra,
    );

    expect(find.text('Rank now'), findsOneWidget);
    expect(find.text('Executive'), findsOneWidget);
    expect(find.text('Aiming for'), findsOneWidget);
    expect(find.text('Elite by March 2027'), findsOneWidget);
    expect(find.text('Each month'), findsOneWidget);
    expect(find.text('Aims for 100 PV'), findsOneWidget);
    // After their why, before their own goal.
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Their why'), lessThan(top('Rank now')));
    expect(top('Rank now'), lessThan(top('Aiming for')));
    expect(top('Aiming for'), lessThan(top('Each month')));
    expect(top('Each month'), lessThan(top('Their own goal')));
  });

  testWidgets('Other: level now, a target with no month, a bare number', (
    tester,
  ) async {
    await _pump(tester, member(volume: 99.5));

    expect(find.text('Level now'), findsOneWidget);
    expect(find.text('Rank now'), findsNothing);
    expect(find.text('Elite'), findsOneWidget);
    expect(find.text('Aims for 99.5'), findsOneWidget);
  });

  testWidgets('an unknown rank reads as stored', (tester) async {
    await _pump(
      tester,
      member(currentLevel: 'Wellness Advocate'),
      model: BusinessModel.doterra,
    );

    expect(find.text('Wellness Advocate'), findsOneWidget);
  });

  testWidgets('no rank and no volume: those rows are left out', (tester) async {
    await _pump(
      tester,
      member(currentLevel: null, volume: null),
      model: BusinessModel.doterra,
    );

    expect(find.text('Rank now'), findsNothing);
    expect(find.text('Each month'), findsNothing);
    expect(find.text('Aiming for'), findsOneWidget);
  });

  testWidgets('a customer shows no rank, even if saved', (tester) async {
    await _pump(
      tester,
      member(stage: Stage.customer, by: DateTime(2027, 3)),
      model: BusinessModel.doterra,
    );

    expect(find.text('Executive'), findsNothing);
    expect(find.text('Elite by March 2027'), findsNothing);
    expect(find.text('Aims for 100 PV'), findsNothing);
  });

  testWidgets('not on the team: no aims, even if saved', (tester) async {
    await _pump(
      tester,
      _person(stage: Stage.customer, ownGoal: 'Pay for the holidays'),
    );

    expect(find.text('What they are aiming for'), findsNothing);
    expect(find.text('Pay for the holidays'), findsNothing);
  });

  testWidgets('Edit in the section header and in ⋯ both edit', (tester) async {
    final calls = await _pump(tester, _person());

    await tester.tap(find.text('Edit'));
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit details'));
    await tester.pumpAndSettle();

    expect(calls.edits, [EditPart.facts, EditPart.everything]);
  });

  testWidgets('Delete asks first; Cancel keeps the person', (tester) async {
    final calls = await _pump(tester, _person());

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Marie'));
    await tester.pumpAndSettle();

    expect(find.text('Delete Marie Dupont?'), findsOneWidget);
    expect(find.text('Their details are removed for good.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(calls.deletes, 0);

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Marie'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(calls.deletes, 1);
  });

  testWidgets('⋯ menu: Log, a Move row per other stage, Edit, Delete', (
    tester,
  ) async {
    final calls = await _pump(tester, _person());

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();

    expect(find.text('Add to history'), findsOneWidget);
    expect(find.text('Move to prospects'), findsNothing);
    expect(find.text('Move to customers'), findsOneWidget);
    expect(find.text('Move to team'), findsOneWidget);
    expect(find.text('Edit details'), findsOneWidget);
    expect(find.text('Delete Marie'), findsOneWidget);
    await tester.tap(find.text('Move to team'));
    await tester.pumpAndSettle();

    expect(calls.moves, [Stage.team]);
  });

  testWidgets('mobile: ⋯ is a sheet titled with the name', (tester) async {
    final calls = await _pump(
      tester,
      _person(stage: Stage.customer),
      size: const Size(390, 844),
    );

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Marie Dupont'), findsNWidgets(2));
    expect(find.text('Move to prospects'), findsOneWidget);
    expect(find.text('Move to customers'), findsNothing);
    expect(find.text('Move to team'), findsOneWidget);
    await tester.tap(find.text('Add to history'));
    await tester.pumpAndSettle();

    expect(calls.logs, 1);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('mobile: Delete in the sheet still asks first', (tester) async {
    final calls = await _pump(tester, _person(), size: const Size(390, 844));

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Marie'));
    await tester.pumpAndSettle();

    expect(find.text('Delete Marie Dupont?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(calls.deletes, 1);
  });

  testWidgets('mobile: Cancel closes the sheet and does nothing', (
    tester,
  ) async {
    final calls = await _pump(tester, _person(), size: const Size(390, 844));

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(
      calls.logs + calls.edits.length + calls.deletes + calls.moves.length,
      0,
    );
  });

  testWidgets('⋯: Change workflow names the current one, then Pause', (
    tester,
  ) async {
    final calls = await _pump(tester, _person(), workflowName: 'Samples');

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    expect(find.text('Samples'), findsOneWidget);
    expect(find.text('Resume'), findsNothing);
    await tester.tap(find.text('Pause — not now'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change workflow'));
    await tester.pumpAndSettle();

    expect(calls.pauses, 1);
    expect(calls.workflowChanges, 1);
  });

  testWidgets('mobile ⋯: a long workflow name sits under the label (#462)', (
    tester,
  ) async {
    await _pump(
      tester,
      _person(),
      size: const Size(390, 844),
      workflowName: 'Wellness consultation proposal for new customers',
    );

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();

    final label = tester.getRect(find.text('Change workflow'));
    final name = tester.getRect(
      find.text('Wellness consultation proposal for new customers'),
    );
    // One line, with the workflow's name below it rather than beside it.
    expect(label.height, lessThan(30));
    expect(name.top, greaterThanOrEqualTo(label.bottom));
  });

  testWidgets('mobile ⋯, paused: Resume instead of Pause', (tester) async {
    final calls = await _pump(
      tester,
      _person(pausedAt: DateTime.utc(2026, 7, 12)),
      size: const Size(390, 844),
    );

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    expect(find.text('Pause — not now'), findsNothing);
    await tester.tap(find.text('Resume'));
    await tester.pumpAndSettle();

    expect(calls.resumes, 1);
  });

  testWidgets('large text: Message and Call stack, one line each', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(
      tester,
      _person(phone: '06 12 34 56 78'),
      size: const Size(390, 844),
    );

    final message = tester.getRect(find.text('Message'));
    final call = tester.getRect(find.text('Call'));
    expect(message.height, call.height, reason: 'no label wraps');
    expect(call.top, greaterThan(message.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop: the facts column is 320 wide, beside the next step', (
    tester,
  ) async {
    await _pump(tester, _person(), size: const Size(1440, 900));

    final facts = find.ancestor(
      of: find.text('Info'),
      matching: find.byType(SectionHeader),
    );
    expect(tester.getSize(facts).width, 320);
    expect(
      tester.getTopLeft(find.text('Where it stands')).dx,
      lessThan(tester.getTopLeft(facts).dx),
    );
  });

  group('sharing', () {
    // Tall enough that the lazy list builds every section.
    Future<_Calls> pump(
      WidgetTester tester,
      Person person, {
      BusinessModel model = BusinessModel.other,
      ContactSharing? sharing,
    }) => _pump(
      tester,
      person,
      size: const Size(800, 2400),
      model: model,
      sharing: sharing,
    );

    Person member({
      Stage stage = Stage.team,
      DateTime? by,
      double? volume = 100,
    }) => Person(
      id: 'p1',
      name: 'Marie Martin',
      stage: stage,
      stageSince: DateTime.utc(2026, 3, 4),
      why: 'More time with my kids',
      ownGoal: 'Pay for the holidays',
      currentLevel: 'Manager',
      targetLevel: 'Elite',
      targetLevelBy: by,
      monthlyVolumeTarget: volume,
      timeAvailable: '10 hours a week',
    );

    final plan = MonthPlan(
      month: DateTime(2026, 10),
      ownVolumeTarget: 200,
      teamVolumeTarget: 3000,
      levelTarget: 'Diamond',
      prospectsTarget: 8,
      customersTarget: 4,
      teamMembersTarget: 1,
      loyaltyTarget: 3,
    );
    const progress = Progress(
      ownVolume: 120,
      prospects: 3,
      customers: 1,
      teamMembers: 0,
      loyalty: 2,
    );

    ContactSharing shared({
      String memberFirstName = 'Marie',
      Set<ShareItem> items = const {},
      bool goals = true,
      MonthPlan? plan,
      bool noPlan = false,
      String? why,
      String? ownGoal,
      String? levelNow = 'Executive',
    }) => (
      shared: SharedGoals(
        memberFirstName: memberFirstName,
        items: {if (goals) ShareItem.goals, ...items},
        plan: noPlan ? null : plan,
        levelNow: levelNow,
        progress: progress,
        why: why,
        ownGoal: ownGoal,
      ),
      invite: null,
    );

    testWidgets('the shared plan replaces the hand-typed volume', (
      tester,
    ) async {
      await pump(
        tester,
        member(),
        model: BusinessModel.doterra,
        sharing: shared(plan: plan),
      );

      expect(find.text('Shared by Marie'), findsOneWidget);
      expect(find.text('Aims for 100 PV'), findsNothing);
      expect(find.text('Each month'), findsNothing);
      expect(find.text('Aims for 200 PV'), findsOneWidget);
      expect(find.text('Aims for 3,000 OV'), findsOneWidget);
      // Level now is the shared one, not the typed one.
      expect(find.text('Executive'), findsOneWidget);
      expect(find.text('Manager'), findsNothing);
      // What sharing does not replace stays, under its own header.
      expect(find.text('What they are aiming for'), findsOneWidget);
      expect(find.text('10 hours a week'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Shared by Marie')).dy,
        lessThan(tester.getTopLeft(find.text('What they are aiming for')).dy),
      );
    });

    testWidgets('their target month stays beside the shared level', (
      tester,
    ) async {
      await pump(
        tester,
        member(by: DateTime(2027, 3)),
        sharing: shared(plan: plan),
      );

      expect(find.text('Diamond by March 2027'), findsOneWidget);
      expect(find.text('Elite by March 2027'), findsNothing);
    });

    testWidgets('activity targets not shared: no count rows', (tester) async {
      await pump(tester, member(), sharing: shared(plan: plan));

      expect(find.text('New prospects'), findsNothing);
      expect(find.text('New customers'), findsNothing);
    });

    testWidgets('activity targets shared: counts as aims', (tester) async {
      await pump(
        tester,
        member(),
        sharing: shared(plan: plan, items: {ShareItem.activityTargets}),
      );

      expect(find.text('New prospects'), findsOneWidget);
      expect(find.text('Aims for 8'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('progress shared: done of aimed, with a bar, none on team', (
      tester,
    ) async {
      await pump(
        tester,
        member(),
        model: BusinessModel.doterra,
        sharing: shared(
          plan: plan,
          items: {ShareItem.activityTargets, ShareItem.progress},
        ),
      );

      expect(find.text('120 of 200 PV'), findsOneWidget);
      expect(find.text('3 of 8'), findsOneWidget);
      expect(find.text('2 of 3'), findsOneWidget);
      expect(find.text('Aims for 3,000 OV'), findsOneWidget);
      // Own volume and the four counts; team volume is typed at close.
      expect(find.byType(LinearProgressIndicator), findsNWidgets(5));
    });

    testWidgets('about me not shared: their why, as you typed it', (
      tester,
    ) async {
      await pump(
        tester,
        member(),
        sharing: shared(plan: plan, why: 'Shared why'),
      );

      expect(find.text('More time with my kids'), findsOneWidget);
      expect(find.text('Shared why'), findsNothing);
    });

    testWidgets('about me shared: theirs, or says it is not written', (
      tester,
    ) async {
      await pump(
        tester,
        member(),
        sharing: shared(
          plan: plan,
          items: {ShareItem.aboutMe},
          why: 'Shared why',
          ownGoal: ' ',
        ),
      );

      expect(find.text('Shared why'), findsOneWidget);
      expect(find.text('More time with my kids'), findsNothing);
      expect(find.text('Pay for the holidays'), findsNothing);
      expect(find.text("Marie hasn't written this yet"), findsOneWidget);
    });

    testWidgets('goals off, about me on', (tester) async {
      await pump(
        tester,
        member(),
        sharing: shared(
          goals: false,
          noPlan: true,
          levelNow: null,
          items: {ShareItem.aboutMe},
          why: 'Shared why',
        ),
      );

      expect(find.text('Connected with Marie'), findsOneWidget);
      expect(find.text('Shared by Marie'), findsNothing);
      expect(find.text('Shared why'), findsOneWidget);
      // Their own typed level and monthly volume come back.
      expect(find.text('Manager'), findsOneWidget);
      expect(find.text('Aims for 100'), findsOneWidget);
      expect(find.textContaining("hasn't set"), findsNothing);
    });

    testWidgets('goals off, activity targets stored: none shown', (
      tester,
    ) async {
      await pump(
        tester,
        member(),
        sharing: shared(
          goals: false,
          plan: plan,
          items: {ShareItem.activityTargets, ShareItem.progress},
        ),
      );

      expect(find.text('Connected with Marie'), findsOneWidget);
      expect(find.text('New prospects'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('goals off: Stop sharing stays in the menu', (tester) async {
      await pump(tester, member(), sharing: shared(goals: false));

      await tester.tap(find.byTooltip('More').last);
      await tester.pumpAndSettle();
      expect(find.text('Stop sharing'), findsOneWidget);
    });

    testWidgets('no plan this month: says so', (tester) async {
      await pump(tester, member(), sharing: shared(noPlan: true));

      expect(find.text("Marie hasn't set this month yet"), findsOneWidget);
      expect(find.text('Aims for 100 PV'), findsNothing);
      expect(find.text('Executive'), findsOneWidget);
    });

    testWidgets('no first name on their account: the contact\'s name', (
      tester,
    ) async {
      await pump(
        tester,
        member(),
        sharing: shared(memberFirstName: '', noPlan: true),
      );

      expect(find.text('Shared by Marie Martin'), findsOneWidget);
      expect(
        find.text("Marie Martin hasn't set this month yet"),
        findsOneWidget,
      );
    });

    testWidgets('no closed month: Level now says it is not set', (
      tester,
    ) async {
      await pump(tester, member(), sharing: shared(plan: plan, levelNow: null));

      expect(find.text("Marie hasn't set this yet"), findsOneWidget);
      // Never a fallback to the level you typed.
      expect(find.text('Manager'), findsNothing);
    });

    testWidgets('a customer shows nothing shared', (tester) async {
      await pump(
        tester,
        member(stage: Stage.customer),
        sharing: shared(plan: plan),
      );

      expect(find.text('Shared by Marie'), findsNothing);
      expect(find.text('Invite to connect'), findsNothing);
    });

    testWidgets('no link: Invite to connect', (tester) async {
      final calls = await pump(
        tester,
        member(),
        sharing: (shared: null, invite: null),
      );

      expect(find.text('Aims for 100'), findsOneWidget);
      await tester.tap(find.text('Invite to connect'));
      expect(calls.invites, 1);
    });

    testWidgets('not loaded: no invite button', (tester) async {
      await pump(tester, member());

      expect(find.text('Invite to connect'), findsNothing);
    });

    testWidgets('invite sent: the code, until when, and Share again', (
      tester,
    ) async {
      final calls = await pump(
        tester,
        member(),
        sharing: (
          shared: null,
          invite: Invite(code: 'ABCDEFGH', expiresAt: DateTime(2026, 11, 14)),
        ),
      );

      expect(find.text('Invite sent · ABCD-EFGH'), findsOneWidget);
      expect(find.text('Works once, until November 14'), findsOneWidget);
      expect(find.text('Invite to connect'), findsNothing);
      await tester.tap(find.text('Share again'));
      expect(calls.invites, 1);
    });

    testWidgets('Stop sharing asks first', (tester) async {
      final calls = await pump(tester, member(), sharing: shared(plan: plan));

      await tester.tap(find.byTooltip('More').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stop sharing'));
      await tester.pumpAndSettle();
      expect(find.text('Stop the connection with Marie?'), findsOneWidget);
      expect(find.textContaining('send them tasks'), findsOneWidget);
      await tester.tap(find.text('Stop'));
      await tester.pumpAndSettle();
      expect(calls.stops, 1);
    });
  });

  testWidgets(
    'phone, scrolled: back, the name, Message and ⋯ stay; the rest goes',
    (tester) async {
      final calls = await _pump(
        tester,
        _person(
          stage: Stage.team,
          phone: '0612345678',
          email: 'marie@example.com',
          instagram: '@marie',
          needs: 'Sleep',
          bio: 'Met at the fair',
          ownGoal: 'Two customers a month',
          stuckOn: 'Finding time',
        ),
        size: const Size(390, 700),
      );
      expect(find.text('Call'), findsOneWidget);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();

      expect(find.text('Marie Dupont'), findsOneWidget);
      expect(find.text('Team since March 2026'), findsNothing);
      expect(find.text('Call'), findsNothing);
      expect(find.byTooltip('More'), findsOneWidget);
      await tester.tap(find.byTooltip('Message'));
      expect(calls.messages, 1);
    },
  );

  testWidgets(
    'tablet scrolled, then a phone: the status bar frost does not stay on',
    (tester) async {
      tester.view.padding = const FakeViewPadding(top: 47);
      await _pump(
        tester,
        _person(
          stage: Stage.team,
          phone: '0612345678',
          email: 'marie@example.com',
          instagram: '@marie',
          needs: 'Sleep',
          bio: 'Met at the fair',
          ownGoal: 'Two customers a month',
          stuckOn: 'Finding time',
        ),
        size: const Size(700, 600),
        scrim: true,
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(_frosted(tester), isTrue);

      tester.view.physicalSize = const Size(390, 700);
      await tester.pumpAndSettle();
      expect(find.byType(CustomScrollView), findsOneWidget);
      expect(_frosted(tester), isFalse);
    },
  );
}
