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
        templates: const [_offer, _thanks],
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

  for (final channel in ['Other app…', 'SMS']) {
    testWidgets('a cancelled or failed $channel keeps the draft', (
      tester,
    ) async {
      final sent = await _open(
        tester,
        person: _person(phone: phone),
        delivered: false,
      );
      await tester.enterText(_text, 'My own words');
      await tester.pump();

      await tester.tap(find.text(channel));
      await tester.pumpAndSettle();

      expect(sent.launched.length + sent.shared.length, 1);
      expect(find.byType(MessageForm), findsOneWidget);
      expect(_typed(tester), 'My own words');
      final again = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, channel),
      );
      expect(again.onPressed, isNotNull);
    });
  }

  testWidgets('opens filled with the step\'s template', (tester) async {
    await _open(
      tester,
      person: _person(phone: phone),
      templateId: 'offer',
    );

    expect(find.text('Message to Anaïs'), findsOneWidget);
    expect(_typed(tester), 'Hi Anaïs! Pauline');
  });

  testWidgets('opens blank and focused with no template', (tester) async {
    await _open(tester, person: _person(phone: phone));

    expect(_typed(tester), isEmpty);
    expect(tester.widget<TextField>(_text).autofocus, isTrue);
    expect(find.text('None'), findsOneWidget);
  });

  testWidgets('a step says nothing is ticked; the contact page does not', (
    tester,
  ) async {
    await _open(tester, person: _person(phone: phone), step: true);
    expect(
      find.text('Nothing is ticked: the step stays to do.'),
      findsOneWidget,
    );
  });

  testWidgets('picking a template after typing asks before replacing', (
    tester,
  ) async {
    await _open(tester, person: _person(phone: phone));
    await tester.enterText(_text, 'My own words');

    await tester.tap(find.text('None'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thanks').last);
    await tester.pumpAndSettle();
    expect(find.text('Replace your text?'), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(_typed(tester), 'My own words');

    await tester.tap(find.text('None'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thanks').last);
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

    await tester.tap(find.text('Samples offer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thanks').last);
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

  testWidgets('SMS opens their thread', (tester) async {
    final sent = await _open(
      tester,
      person: _person(phone: phone),
      templateId: 'offer',
    );
    await tester.tap(find.text('SMS'));
    await tester.pumpAndSettle();

    expect(sent.launched.single.scheme, 'sms');
    expect(sent.launched.single.toString(), contains('0612345678?body='));
  });

  testWidgets('Other app shares the text', (tester) async {
    final sent = await _open(
      tester,
      person: _person(phone: phone),
      templateId: 'offer',
    );
    await tester.tap(find.text('Other app…'));
    await tester.pumpAndSettle();

    expect(sent.shared, ['Hi Anaïs! Pauline']);
  });

  testWidgets('no phone: Copy is the main button, no WhatsApp or SMS', (
    tester,
  ) async {
    final sent = await _open(
      tester,
      person: _person(email: 'a@example.com'),
      templateId: 'offer',
    );

    expect(find.text('WhatsApp'), findsNothing);
    expect(find.text('SMS'), findsNothing);
    expect(find.text('Other app…'), findsOneWidget);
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

  testWidgets('web: Copy only', (tester) async {
    await _open(
      tester,
      person: _person(phone: phone),
      templateId: 'offer',
      web: true,
    );

    expect(find.widgetWithText(FilledButton, 'Copy'), findsOneWidget);
    expect(find.text('WhatsApp'), findsNothing);
    expect(find.text('SMS'), findsNothing);
    expect(find.text('Other app…'), findsNothing);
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
    expect(find.text('SMS'), findsOneWidget);
  });

  testWidgets('blank text sends nothing', (tester) async {
    final sent = await _open(tester, person: _person(phone: phone));

    await tester.tap(find.widgetWithText(FilledButton, 'WhatsApp'));
    await tester.pumpAndSettle();
    expect(sent.launched, isEmpty);
    expect(find.byType(MessageForm), findsOneWidget);
  });
}
