import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/core/ui/loomia_dialog.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:loomia/features/messages/presentation/message_sheet.dart';
import 'package:material_ui/material_ui.dart';

import '../../contacts/fake_people_repository.dart';
import '../../contacts/presentation/form_harness.dart';

const _offer = MessageTemplate(
  id: 'offer',
  name: 'Samples offer',
  body: 'Hi {first_name}! {my_first_name}',
);
const _thanks = MessageTemplate(id: 'thanks', name: 'Thanks', body: 'Thanks!');

Person _person({String? phone, String? instagram, String? email}) => Person(
  id: 'anais',
  name: 'Anaïs Durand',
  stage: Stage.customer,
  stageSince: DateTime.utc(2026, 5, 1),
  phone: phone,
  instagram: instagram,
  email: email,
);

typedef _Sent = ({
  List<Uri> launched,
  List<String> shared,
  List<String> copied,
  FakePeopleRepository people,
});

Future<_Sent> _open(
  WidgetTester tester, {
  required Person person,
  String? templateId,
  bool web = false,
  bool ios = false,
  String? region = 'FR',
  bool step = false,
  bool delivered = true,
  List<MessageTemplate> templates = const [_offer, _thanks],
}) async {
  final launched = <Uri>[];
  final shared = <String>[];
  final copied = <String>[];
  final people = FakePeopleRepository([person]);
  await pumpFormHarness(
    tester,
    people: people,
    open: (context) => LoomiaDialog.show<void>(
      context,
      (_) => MessageForm(
        person: person,
        templates: templates,
        templateId: templateId,
        myFirstName: 'Pauline',
        step: step,
        web: web,
        ios: ios,
        region: region,
        onLaunch: (uri) async {
          launched.add(uri);
          return delivered;
        },
        onShare: (text) async {
          shared.add(text);
          return delivered;
        },
        onCopy: (text) async => copied.add(text),
      ),
    ),
    result: (_) {},
  );
  return (launched: launched, shared: shared, copied: copied, people: people);
}

Finder get _text => find.descendant(
  of: find.byType(MessageForm),
  matching: find.byType(TextField),
);

String _typed(WidgetTester tester) =>
    tester.widget<TextField>(_text).controller!.text;

void main() {
  const phone = '06 12 34 56 78';

  /// The ⌄ beside the main send, then [channel] in its menu.
  Future<void> more(WidgetTester tester, String channel) async {
    await tester.tap(find.byTooltip('More ways to send'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, channel));
    await tester.pumpAndSettle();
  }

  /// From the list, Blank message: an empty text to write.
  Future<void> blank(WidgetTester tester) async {
    await tester.tap(find.text('Blank message'));
    await tester.pumpAndSettle();
  }

  testWidgets('opens filled with the step\'s template', (tester) async {
    await _open(
      tester,
      person: _person(phone: phone),
      templateId: 'offer',
    );

    expect(find.text('Message to Anaïs'), findsOneWidget);
    expect(_typed(tester), 'Hi Anaïs! Pauline');
    expect(find.text('Template: Samples offer'), findsOneWidget);
    expect(tester.widget<TextField>(_text).autofocus, isFalse);
  });

  testWidgets('opens blank on the template list: no text field, no keyboard', (
    tester,
  ) async {
    await _open(tester, person: _person(phone: phone));

    expect(_text, findsNothing);
    expect(find.text('Blank message'), findsOneWidget);
    expect(find.text('Samples offer'), findsOneWidget);
    // Each row shows its first line, filled in for them.
    expect(find.text('Hi Anaïs! Pauline'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('a template from the list fills the text', (tester) async {
    await _open(tester, person: _person(phone: phone));
    await tester.tap(find.text('Thanks'));
    await tester.pumpAndSettle();

    expect(_typed(tester), 'Thanks!');
    expect(tester.widget<TextField>(_text).autofocus, isFalse);
  });

  testWidgets('Blank message: an empty text, focused', (tester) async {
    await _open(tester, person: _person(phone: phone));
    await blank(tester);

    expect(_typed(tester), isEmpty);
    expect(tester.widget<TextField>(_text).autofocus, isTrue);
    expect(find.text('Template: None'), findsOneWidget);
  });

  testWidgets('no templates at all: straight to writing', (tester) async {
    await _open(
      tester,
      person: _person(phone: phone),
      templates: const [],
    );

    expect(_text, findsOneWidget);
    expect(find.text('Blank message'), findsNothing);
    expect(find.text('Change'), findsNothing);
  });

  testWidgets('a step says nothing is ticked; the contact page does not', (
    tester,
  ) async {
    await _open(
      tester,
      person: _person(phone: phone),
      templateId: 'offer',
      step: true,
    );
    expect(
      find.text('Nothing is ticked: the step stays to do.'),
      findsOneWidget,
    );
  });

  testWidgets('templates arriving after typing keep the writing view', (
    tester,
  ) async {
    final templates = ValueNotifier<List<MessageTemplate>>(const []);
    addTearDown(templates.dispose);
    final person = _person(phone: phone);
    await pumpFormHarness(
      tester,
      people: FakePeopleRepository([person]),
      open: (context) => LoomiaDialog.show<void>(
        context,
        (_) => ValueListenableBuilder(
          valueListenable: templates,
          builder: (_, list, _) => MessageForm(
            person: person,
            templates: list,
            myFirstName: 'Pauline',
            region: 'FR',
            onLaunch: (_) async => true,
            onShare: (_) async => true,
            onCopy: (_) async {},
          ),
        ),
      ),
      result: (_) {},
    );
    await tester.enterText(_text, 'My own words');

    templates.value = const [_offer, _thanks];
    await tester.pumpAndSettle();

    expect(_typed(tester), 'My own words');
    expect(find.text('Blank message'), findsNothing);
  });

  testWidgets('Blank message after typing asks, then clears the text', (
    tester,
  ) async {
    await _open(tester, person: _person(phone: phone));
    await blank(tester);
    await tester.enterText(_text, 'My own words');

    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await blank(tester);
    expect(find.text('Replace your text?'), findsOneWidget);
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();

    expect(_typed(tester), isEmpty);
  });

  testWidgets('Change, then Back: the typed text stays', (tester) async {
    await _open(tester, person: _person(phone: phone));
    await blank(tester);
    await tester.enterText(_text, 'My own words');

    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(find.text('Back'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    expect(_typed(tester), 'My own words');
  });

  testWidgets('picking a template after typing asks before replacing', (
    tester,
  ) async {
    await _open(tester, person: _person(phone: phone));
    await blank(tester);
    await tester.enterText(_text, 'My own words');

    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thanks'));
    await tester.pumpAndSettle();
    expect(find.text('Replace your text?'), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(_typed(tester), 'My own words');

    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thanks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();
    expect(_typed(tester), 'Thanks!');
  });

  testWidgets('switching from an untouched template replaces without asking', (
    tester,
  ) async {
    await _open(
      tester,
      person: _person(phone: phone),
      templateId: 'offer',
    );

    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thanks'));
    await tester.pumpAndSettle();

    expect(find.text('Replace your text?'), findsNothing);
    expect(_typed(tester), 'Thanks!');
  });

  testWidgets('WhatsApp opens their chat with the edited text', (tester) async {
    final sent = await _open(
      tester,
      person: _person(phone: phone),
      templateId: 'offer',
    );
    await tester.enterText(_text, 'Hi Anaïs, see you!');
    await tester.tap(find.widgetWithText(FilledButton, 'WhatsApp'));
    await tester.pumpAndSettle();

    expect(
      sent.launched.single.toString(),
      'https://wa.me/33612345678?text=${Uri.encodeComponent('Hi Anaïs, see you!')}',
    );
    expect(find.byType(MessageForm), findsNothing);
    expect(sent.people.calls.where((c) => c != 'list()'), isEmpty);
  });

  testWidgets('one send button: the rest sit behind its ⌄', (tester) async {
    await _open(
      tester,
      person: _person(phone: phone),
      templateId: 'offer',
    );

    expect(find.text('SMS'), findsNothing);
    expect(find.text('Other app…'), findsNothing);
    await tester.tap(find.byTooltip('More ways to send'));
    await tester.pumpAndSettle();
    for (final channel in ['SMS', 'Other app…', 'Copy']) {
      expect(find.widgetWithText(ListTile, channel), findsOneWidget);
    }
    expect(find.widgetWithText(ListTile, 'WhatsApp'), findsNothing);
  });

  testWidgets('Cancel at the start, the send hugging the end', (tester) async {
    // A phone, where the dialog is a sheet as wide as the screen.
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Copy: a label short enough for the test font to leave room.
    await _open(
      tester,
      person: _person(instagram: '@anais.d'),
      templateId: 'offer',
    );

    final cancel = tester.getRect(find.widgetWithText(TextButton, 'Cancel'));
    final send = tester.getRect(find.widgetWithText(FilledButton, 'Copy'));
    final arrow = tester.getRect(find.byTooltip('More ways to send'));
    // As wide as its label needs, not the rest of the row.
    expect(send.left - cancel.right, greaterThan(50));
    expect(arrow.left, greaterThan(send.right));
  });

  testWidgets('the ⌄ turns up while the menu is open', (tester) async {
    await _open(
      tester,
      person: _person(phone: phone),
      templateId: 'offer',
    );
    double turns() => tester
        .widget<AnimatedRotation>(
          find.descendant(
            of: find.byTooltip('More ways to send'),
            matching: find.byType(AnimatedRotation),
          ),
        )
        .turns;

    expect(turns(), 0);
    await tester.tap(find.byTooltip('More ways to send'));
    await tester.pumpAndSettle();
    expect(turns(), 0.5);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(turns(), 0);
    expect(find.byType(MessageForm), findsOneWidget);
  });

  testWidgets('the menu opens above the ⌄, clear of it, right edges aligned', (
    tester,
  ) async {
    await _open(
      tester,
      person: _person(phone: phone),
      templateId: 'offer',
    );
    final arrow = tester.getRect(find.byTooltip('More ways to send'));
    await tester.tap(find.byTooltip('More ways to send'));
    await tester.pumpAndSettle();

    final menu = tester.getRect(
      find
          .ancestor(
            of: find.widgetWithText(ListTile, 'Copy'),
            matching: find.byType(Material),
          )
          .last,
    );
    expect(menu.bottom, moreOrLessEquals(arrow.top - 8, epsilon: 1));
    expect(menu.right, moreOrLessEquals(arrow.right, epsilon: 1));
  });

  testWidgets('SMS opens their thread', (tester) async {
    final sent = await _open(
      tester,
      person: _person(phone: phone),
      templateId: 'offer',
    );
    await more(tester, 'SMS');

    expect(sent.launched.single.scheme, 'sms');
    expect(sent.launched.single.toString(), contains('0612345678?body='));
  });

  testWidgets('Other app shares the text', (tester) async {
    final sent = await _open(
      tester,
      person: _person(phone: phone),
      templateId: 'offer',
    );
    await more(tester, 'Other app…');

    expect(sent.shared, ['Hi Anaïs! Pauline']);
  });

  for (final channel in ['Other app…', 'SMS']) {
    testWidgets('a cancelled or failed $channel keeps the draft', (
      tester,
    ) async {
      final sent = await _open(
        tester,
        person: _person(phone: phone),
        templateId: 'offer',
        delivered: false,
      );
      await tester.enterText(_text, 'My own words');
      await tester.pump();

      await more(tester, channel);

      expect(sent.launched.length + sent.shared.length, 1);
      expect(find.byType(MessageForm), findsOneWidget);
      expect(_typed(tester), 'My own words');
      final again = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'WhatsApp'),
      );
      expect(again.onPressed, isNotNull);
    });
  }

  testWidgets('no phone: Copy is the main button, Other app in the menu', (
    tester,
  ) async {
    final sent = await _open(
      tester,
      person: _person(email: 'a@example.com'),
      templateId: 'offer',
    );

    expect(find.text('WhatsApp'), findsNothing);
    await tester.tap(find.byTooltip('More ways to send'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Other app…'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'SMS'), findsNothing);
    await tester.tap(find.byTooltip('More ways to send'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Copy'));
    await tester.pumpAndSettle();
    expect(sent.copied, ['Hi Anaïs! Pauline']);
    expect(sent.launched, isEmpty);
  });

  testWidgets('Instagram: Copy then opens their profile', (tester) async {
    final sent = await _open(
      tester,
      person: _person(instagram: '@anais.d'),
      templateId: 'offer',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Copy'));
    await tester.pumpAndSettle();

    expect(sent.copied, ['Hi Anaïs! Pauline']);
    expect(sent.launched.single.toString(), 'https://instagram.com/anais.d');
  });

  testWidgets('web: Copy only, no ⌄', (tester) async {
    await _open(
      tester,
      person: _person(phone: phone),
      templateId: 'offer',
      web: true,
    );

    expect(find.widgetWithText(FilledButton, 'Copy'), findsOneWidget);
    expect(find.byTooltip('More ways to send'), findsNothing);
    expect(find.text('WhatsApp'), findsNothing);
  });

  testWidgets('region unknown: Other app is the main button, no WhatsApp', (
    tester,
  ) async {
    await _open(
      tester,
      person: _person(phone: phone),
      templateId: 'offer',
      region: null,
    );

    expect(find.text('WhatsApp'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Other app…'), findsOneWidget);
    await tester.tap(find.byTooltip('More ways to send'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'SMS'), findsOneWidget);
  });

  testWidgets('blank text sends nothing', (tester) async {
    final sent = await _open(tester, person: _person(phone: phone));
    await blank(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'WhatsApp'));
    await tester.pumpAndSettle();
    expect(sent.launched, isEmpty);
    expect(find.byType(MessageForm), findsOneWidget);
  });
}
