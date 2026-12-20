import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/business_model/business_model.dart';
import 'package:loomia/core/ui/contact_row.dart';
import 'package:loomia/core/ui/empty_state.dart';
import 'package:loomia/core/ui/hero_panel.dart';
import 'package:loomia/core/ui/loomia_avatar.dart';
import 'package:loomia/core/ui/loomia_chip.dart';
import 'package:loomia/core/ui/loomia_dialog.dart';
import 'package:loomia/core/ui/sprout_icon.dart';
import 'package:loomia/core/ui/tag_chip.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/tag.dart';
import 'package:loomia/features/contacts/presentation/contact_list.dart';
import 'package:loomia/features/contacts/presentation/stage_filter.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

Person _person(
  String id,
  String name,
  Stage stage, {
  String? bio,
  DateTime? loyaltySince,
  Set<String> tags = const {},
}) => Person(
  id: id,
  name: name,
  stage: stage,
  bio: bio,
  stageSince: DateTime.utc(2026, 3, 4),
  loyaltySince: loyaltySince,
  tagIds: tags,
);

const _phone = Size(390, 844);
const _tablet = Size(800, 900);

final _book = [
  _person('1', 'Anne Martin', Stage.prospect, bio: 'Nurse'),
  _person('2', 'Bruno Leroy', Stage.customer),
  _person('3', 'Hélène Petit', Stage.team),
];

Future<void> _pump(
  WidgetTester tester, {
  List<Person>? people,
  ValueChanged<Person>? onOpen,
  VoidCallback? onAdd,
  Future<void> Function()? onRefresh,
  VoidCallback? onImport,
  Future<bool> Function(List<Person> people, Stage stage)? onMove,
  Future<bool> Function(List<Person> people)? onChangeWorkflow,
  Future<bool> Function(List<Person> people)? onDelete,
  Future<bool> Function(List<Person> people)? onTag,
  List<Tag> tags = const [],
  ValueChanged<bool>? onPickingChanged,
  Size size = _tablet,
  BusinessModel model = BusinessModel.doterra,
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: theme ?? AppTheme.light,
      home: Scaffold(
        body: ContactList(
          people: people ?? _book,
          onOpen: onOpen ?? (_) {},
          onAdd: onAdd ?? () {},
          onRefresh: onRefresh ?? () async {},
          onMove: onMove ?? (_, _) async => true,
          onChangeWorkflow: onChangeWorkflow ?? (_) async => true,
          onDelete: onDelete ?? (_) async => true,
          onTag: onTag ?? (_) async => true,
          tags: tags,
          onImport: onImport,
          onPickingChanged: onPickingChanged,
          model: model,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists everyone with their stage and a subtitle', (tester) async {
    await _pump(tester);

    expect(find.byType(ContactRow), findsNWidgets(3));
    expect(find.text('Nurse'), findsOneWidget);
    // The stage is a badge on the avatar, not a chip (#671).
    final bruno = find.widgetWithText(ContactRow, 'Bruno Leroy');
    expect(
      find.descendant(of: bruno, matching: find.byType(LoomiaChip)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: bruno,
        matching: find.byIcon(Icons.shopping_bag_outlined),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the stage chips show the stage icons, selected too', (
    tester,
  ) async {
    await _pump(tester);
    // The selected fill says it's on; no checkmark replaces the icon.
    await tester.tap(find.widgetWithText(FilterChip, 'Prospects'));
    await tester.pumpAndSettle();

    for (final (label, stage) in [
      ('Prospects', Stage.prospect),
      ('Customers', Stage.customer),
      ('Team', Stage.team),
    ]) {
      final chip = find.widgetWithText(FilterChip, label);
      expect(tester.widget<FilterChip>(chip).showCheckmark, isFalse);
      expect(
        find.descendant(
          of: find.widgetWithText(FilterChip, label),
          matching: switch (stage) {
            Stage.prospect => find.byType(SproutIcon),
            Stage.customer => find.byIcon(Icons.shopping_bag_outlined),
            Stage.team => find.byIcon(Icons.group_outlined),
          },
        ),
        findsOneWidget,
      );
    }
  });

  testWidgets('search and filters sit in the hero', (tester) async {
    await _pump(tester, size: _phone);

    for (final finder in [
      find.byType(TextField),
      find.widgetWithText(FilterChip, 'Prospects'),
      find.text('3 people'),
    ]) {
      expect(
        find.descendant(of: find.byType(HeroPanel), matching: finder),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(
        of: find.byType(HeroPanel),
        matching: find.byType(ContactRow),
      ),
      findsNothing,
    );
  });

  testWidgets('a stage chip filters the list', (tester) async {
    await _pump(tester);

    await tester.tap(find.widgetWithText(FilterChip, 'Customers'));
    await tester.pumpAndSettle();

    expect(find.byType(ContactRow), findsOneWidget);
    expect(find.text('Bruno Leroy'), findsOneWidget);
  });

  testWidgets('several stage chips: people in any; tapped again, off', (
    tester,
  ) async {
    await _pump(tester);
    final customers = find.widgetWithText(FilterChip, 'Customers');
    final team = find.widgetWithText(FilterChip, 'Team');

    await tester.tap(customers);
    await tester.pumpAndSettle();
    await tester.tap(team);
    await tester.pumpAndSettle();
    expect(find.byType(ContactRow), findsNWidgets(2));

    await tester.tap(customers);
    await tester.pumpAndSettle();
    expect(find.byType(ContactRow), findsOneWidget);
    expect(tester.widget<FilterChip>(customers).selected, isFalse);

    await tester.tap(team);
    await tester.pumpAndSettle();
    expect(find.byType(ContactRow), findsNWidgets(3));
  });

  group('the LRP chip', () {
    final book = [
      ..._book,
      _person(
        '4',
        'Claire Moreau',
        Stage.customer,
        loyaltySince: DateTime(2026, 10, 2),
      ),
      _person('5', 'Denis Roy', Stage.team, loyaltySince: DateTime(2026, 9, 1)),
    ];

    testWidgets('hidden while nobody has an LRP', (tester) async {
      await _pump(tester);

      expect(find.widgetWithText(FilterChip, 'LRP'), findsNothing);
    });

    testWidgets('filters within the stage chosen', (tester) async {
      await _pump(tester, people: book);

      await tester.tap(find.widgetWithText(FilterChip, 'LRP'));
      await tester.pumpAndSettle();
      expect(find.byType(ContactRow), findsNWidgets(2));

      await tester.tap(find.widgetWithText(FilterChip, 'Customers'));
      await tester.pumpAndSettle();
      expect(find.byType(ContactRow), findsOneWidget);
      expect(find.text('Claire Moreau'), findsOneWidget);
    });

    testWidgets('reads Loyalty orders for Other', (tester) async {
      await _pump(tester, people: book, model: BusinessModel.other);

      expect(find.widgetWithText(FilterChip, 'Loyalty orders'), findsOneWidget);
    });
  });

  testWidgets('search ignores accents and case', (tester) async {
    await _pump(tester);

    await tester.enterText(find.byType(TextField), 'HELENE');
    await tester.pumpAndSettle();

    expect(find.byType(ContactRow), findsOneWidget);
    expect(find.text('Hélène Petit'), findsOneWidget);
  });

  testWidgets('the clear button shows once typing, and empties the search', (
    tester,
  ) async {
    await _pump(tester);
    final clear = find.byTooltip('Clear text');
    expect(clear, findsNothing);

    await tester.enterText(find.byType(TextField), 'HELENE');
    await tester.pumpAndSettle();
    expect(find.byType(ContactRow), findsOneWidget);

    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(clear, findsNothing);
    expect(find.text('HELENE'), findsNothing);
    expect(find.byType(ContactRow), findsNWidgets(3));
  });

  testWidgets('phone: scrolled, the title and the search stay; the filters '
      'button brings the chips back', (tester) async {
    await _pump(
      tester,
      size: _phone,
      people: [
        for (var i = 0; i < 30; i++)
          _person(
            '$i',
            'Person ${i.toString().padLeft(2, '0')}',
            i.isEven ? Stage.prospect : Stage.customer,
          ),
      ],
    );
    await tester.tap(find.widgetWithText(FilterChip, 'Prospects'));
    await tester.pumpAndSettle();
    // At rest the chips say it; the count stays the book's.
    expect(find.text('30 people'), findsOneWidget);
    expect(find.text('15 of 30'), findsNothing);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
    await tester.pumpAndSettle();

    final search = tester.getRect(find.byType(TextField));
    expect(search.top, greaterThan(0));
    expect(search.bottom, lessThan(200));
    expect(find.byType(StageFilter), findsNothing);
    expect(find.text('15 of 30'), findsOneWidget);
    expect(find.text('30 people'), findsNothing);
    final filters = find.byTooltip('Show filters, 1 on');
    expect(filters, findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    await tester.tap(filters);
    await tester.pumpAndSettle();
    expect(find.byType(StageFilter), findsOneWidget);
    expect(find.text('Contacts'), findsOneWidget);

    // Collapsed again, the pinned search still searches. One row is short,
    // but the hero keeps its room (#662): it stays collapsed, the search
    // where it was.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Person 28');
    await tester.pumpAndSettle();
    expect(find.byType(ContactRow), findsOneWidget);
    expect(find.byType(StageFilter), findsNothing);
    expect(tester.getRect(find.byType(TextField)).bottom, lessThan(200));
  });

  testWidgets('nothing matching says so in one line', (tester) async {
    await _pump(tester);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();

    expect(find.byType(ContactRow), findsNothing);
    expect(find.text('Nobody matches.'), findsOneWidget);
  });

  testWidgets('an empty book offers to add someone', (tester) async {
    var adds = 0;
    await _pump(tester, people: const [], onAdd: () => adds++);

    expect(find.byType(EmptyState), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Add someone'));
    expect(adds, 1);
  });

  testWidgets('phone: an empty book still shows its empty state', (
    tester,
  ) async {
    await _pump(tester, people: const [], size: _phone);

    expect(find.byType(EmptyState), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Add someone'), findsOneWidget);
  });

  testWidgets('tapping a row opens that person', (tester) async {
    Person? opened;
    await _pump(tester, onOpen: (person) => opened = person);

    await tester.tap(find.text('Bruno Leroy'));

    expect(opened?.id, '2');
  });

  testWidgets('pulling down refreshes', (tester) async {
    var refreshes = 0;
    await _pump(tester, onRefresh: () async => refreshes++);

    await tester.fling(find.text('Anne Martin'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(refreshes, 1);
  });

  testWidgets('a paused prospect reads Not now · paused in July', (
    tester,
  ) async {
    await _pump(
      tester,
      people: [
        Person(
          id: 'p1',
          name: 'Sarah Martin',
          stage: Stage.prospect,
          prospectStatus: ProspectStatus.notNow,
          stageSince: DateTime.utc(2026, 3, 4),
          pausedAt: DateTime(2026, 7, 12),
        ),
      ],
    );

    expect(find.text('Not now · paused in July'), findsOneWidget);
  });

  testWidgets('the import is in the toolbar and the empty state', (
    tester,
  ) async {
    var imports = 0;
    await _pump(tester, people: const [], onImport: () => imports++);

    await tester.tap(find.byTooltip('Import from your contacts'));
    await tester.tap(
      find.widgetWithText(TextButton, 'Import from your contacts'),
    );

    expect(imports, 2);
  });

  testWidgets('no import without an address book', (tester) async {
    await _pump(tester, people: const []);

    expect(find.text('Import from your contacts'), findsNothing);
    expect(find.byTooltip('Import from your contacts'), findsNothing);
  });

  group('tags', () {
    const lyon = Tag(id: 'lyon', name: 'Lyon', color: TagColor.sage);
    const sleep = Tag(id: 'sleep', name: 'Sleep', color: TagColor.sky);
    final book = [
      _person('1', 'Anne Martin', Stage.customer, tags: {'lyon', 'sleep'}),
      _person('2', 'Bruno Leroy', Stage.customer, tags: {'lyon'}),
      _person('3', 'Hélène Petit', Stage.prospect, tags: {'lyon', 'sleep'}),
      _person('4', 'Zoé Roux', Stage.customer),
    ];

    testWidgets('wrapped chip rows keep a gap without padded targets', (
      tester,
    ) async {
      // The web on a computer: chips shrink to their 32px.
      await _pump(
        tester,
        people: [
          ...book,
          _person('5', 'Lou', Stage.customer, loyaltySince: DateTime(2026)),
        ],
        tags: const [lyon, sleep],
        size: _phone,
        theme: AppTheme.light.copyWith(
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      );

      final first = tester.getRect(
        find.widgetWithText(FilterChip, 'Prospects'),
      );
      final loyalty = tester.getRect(find.widgetWithText(FilterChip, 'LRP'));
      expect(loyalty.top - first.bottom, AppSpacing.sm);
      expect(
        tester.getTopLeft(find.byType(TagFilter)).dy - loyalty.bottom,
        AppSpacing.sm,
      );
    });

    testWidgets('no tag yet: no tag row', (tester) async {
      await _pump(tester, people: book);
      expect(find.byType(TagFilter), findsNothing);
    });

    testWidgets('two on narrow to people with both, within the stage', (
      tester,
    ) async {
      await _pump(tester, people: book, tags: const [lyon, sleep]);
      await tester.tap(find.widgetWithText(FilterChip, 'Customers'));
      await tester.tap(
        find.descendant(
          of: find.byType(TagFilter),
          matching: find.text('Lyon'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bruno Leroy'), findsOneWidget);
      expect(find.text('Zoé Roux'), findsNothing);

      await tester.tap(
        find.descendant(
          of: find.byType(TagFilter),
          matching: find.text('Sleep'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Anne Martin'), findsOneWidget);
      expect(find.text('Bruno Leroy'), findsNothing);
      expect(find.text('Hélène Petit'), findsNothing);
    });

    testWidgets('a tag deleted meanwhile no longer filters', (tester) async {
      await _pump(tester, people: book, tags: const [lyon, sleep]);
      await tester.tap(
        find.descendant(
          of: find.byType(TagFilter),
          matching: find.text('Sleep'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bruno Leroy'), findsNothing);

      await _pump(tester, people: book, tags: const [lyon]);
      expect(find.text('Bruno Leroy'), findsOneWidget);
    });

    testWidgets('rows carry their tags as dots, +N past three', (tester) async {
      final many = [
        for (final (i, color) in TagColor.values.take(5).indexed)
          Tag(id: 't$i', name: 'T$i', color: color),
      ];
      await _pump(
        tester,
        people: [
          _person(
            '1',
            'Anne Martin',
            Stage.customer,
            tags: {for (final t in many) t.id},
          ),
        ],
        tags: many,
      );
      expect(find.byType(TagDots), findsOneWidget);
      expect(find.text('+2'), findsOneWidget);
    });

    testWidgets('Tag acts on the picked people', (tester) async {
      List<Person>? tagged;
      await _pump(
        tester,
        people: book,
        tags: const [lyon],
        size: _phone,
        onTag: (people) async {
          tagged = people;
          return true;
        },
      );
      await tester.longPress(find.text('Anne Martin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bruno Leroy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tag'));
      await tester.pumpAndSettle();

      expect([for (final p in tagged!) p.id], unorderedEquals(['1', '2']));
    });
  });

  group('picking several', () {
    testWidgets('a long press starts it; a tap then picks, not opens', (
      tester,
    ) async {
      Person? opened;
      final picking = <bool>[];
      await _pump(
        tester,
        onOpen: (person) => opened = person,
        onPickingChanged: picking.add,
      );

      await tester.longPress(find.text('Anne Martin'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);

      await tester.tap(find.text('Bruno Leroy'));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);
      expect(opened, isNull);
      expect(picking, [true]);
    });

    testWidgets('a picked avatar turns into a check', (tester) async {
      await _pump(tester);

      await tester.longPress(find.text('Anne Martin'));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.byType(LoomiaAvatar), findsNWidgets(2));
      expect(find.byType(Checkbox), findsNothing);
    });

    testWidgets('unpicking the last one ends it', (tester) async {
      final picking = <bool>[];
      await _pump(tester, onPickingChanged: picking.add);

      await tester.longPress(find.text('Anne Martin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anne Martin'));
      await tester.pumpAndSettle();

      expect(find.text('Contacts'), findsOneWidget);
      expect(picking, [true, false]);
    });

    testWidgets('✕ ends it', (tester) async {
      await _pump(tester);

      await tester.longPress(find.text('Anne Martin'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Stop selecting'));
      await tester.pumpAndSettle();

      expect(find.text('Contacts'), findsOneWidget);
    });

    testWidgets('Select starts it where there is a mouse, not on a phone', (
      tester,
    ) async {
      await _pump(tester, size: _phone);
      expect(find.byTooltip('Select'), findsNothing);

      await _pump(tester);
      await tester.tap(find.byTooltip('Select'));
      await tester.pumpAndSettle();

      expect(find.text('0 selected'), findsOneWidget);
    });

    testWidgets('Select all picks who the filter shows', (tester) async {
      await _pump(tester);

      await tester.tap(find.widgetWithText(FilterChip, 'Customers'));
      await tester.pump();
      await tester.tap(find.byTooltip('Select'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();

      expect(find.text('1 selected'), findsOneWidget);
    });

    testWidgets('on a phone the actions are a labelled bar at the bottom', (
      tester,
    ) async {
      await _pump(tester, size: _phone);

      await tester.longPress(find.text('Anne Martin'));
      await tester.pumpAndSettle();

      for (final label in ['Move to…', 'Change workflow', 'Tag', 'Delete']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(
        tester.getTopLeft(find.text('Delete')).dy,
        greaterThan(tester.getTopLeft(find.text('Bruno Leroy')).dy),
      );
    });

    testWidgets('Move to… offers only stages someone is not in, and moves '
        'only them', (tester) async {
      (List<Person>, Stage)? moved;
      await _pump(
        tester,
        onMove: (people, stage) async {
          moved = (people, stage);
          return true;
        },
      );

      await tester.longPress(find.text('Anne Martin'));
      await tester.pump();
      await tester.tap(find.text('Bruno Leroy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to…'));
      await tester.pumpAndSettle();

      expect(find.text('Move 2 people to…'), findsOneWidget);
      expect(
        find.text('1 of 2 moves, the others are there already'),
        findsNWidgets(2),
      );
      expect(
        find.descendant(
          of: find.byType(LoomiaDialog),
          matching: find.text('Team'),
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(LoomiaDialog),
          matching: find.text('Customers'),
        ),
      );
      await tester.pumpAndSettle();

      expect([for (final person in moved!.$1) person.id], ['1']);
      expect(moved!.$2, Stage.customer);
      // Done: the picking ends.
      expect(find.text('Contacts'), findsOneWidget);
    });

    testWidgets('a move not done keeps the picking', (tester) async {
      await _pump(tester, onMove: (_, _) async => false);

      await tester.longPress(find.text('Anne Martin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to…'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(LoomiaDialog),
          matching: find.text('Prospects'),
        ),
        findsNothing,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(LoomiaDialog),
          matching: find.text('Team'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 selected'), findsOneWidget);
    });

    testWidgets('workflow only for people in one stage', (tester) async {
      List<Person>? changed;
      await _pump(
        tester,
        onChangeWorkflow: (people) async {
          changed = people;
          return true;
        },
      );
      ButtonStyleButton workflow() => tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('Workflow'),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      );

      await tester.longPress(find.text('Anne Martin'));
      await tester.pump();
      await tester.tap(find.text('Bruno Leroy'));
      await tester.pumpAndSettle();
      expect(workflow().onPressed, isNull);

      await tester.tap(find.text('Bruno Leroy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Workflow'));
      await tester.pumpAndSettle();

      expect([for (final person in changed!) person.id], ['1']);
    });

    testWidgets('delete asks first', (tester) async {
      List<Person>? deleted;
      await _pump(
        tester,
        size: _phone,
        onDelete: (people) async {
          deleted = people;
          return true;
        },
      );

      await tester.longPress(find.text('Anne Martin'));
      await tester.pump();
      await tester.tap(find.text('Bruno Leroy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Delete 2 people?'), findsOneWidget);
      expect(deleted, isNull);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect([for (final person in deleted!) person.id], ['1', '2']);
    });
  });
}
