import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/router/app_router.dart';
import 'package:loomia/app/router/routes.dart';
import 'package:loomia/core/ui/action_item.dart';
import 'package:loomia/core/ui/tick_ring.dart';
import 'package:loomia/features/auth/domain/account.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app_harness.dart';
import 'features/auth/fake_auth_repository.dart';
import 'features/calendar/fake_event_repository.dart';
import 'features/contacts/fake_activity_repository.dart';
import 'features/contacts/fake_people_repository.dart';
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

  testWidgets('today tutorial', skip: _lang.isEmpty, (tester) async {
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

  testWidgets('follow-up tutorial', skip: _lang.isEmpty, (tester) async {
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
}

/// Plays [scenes] on the app opened at [path], each held as long as its
/// line, and writes `build/video/<lang>/<name>/`: screen.mp4 and
/// timeline.json, when each scene starts.
Future<void> _record(
  WidgetTester tester,
  String name,
  String path,
  Map<String, Future<void> Function()> Function(_Video video) scenes,
) async {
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
    people: FakePeopleRepository(sampleBook(_lang))..activities = activities,
    activities: activities,
    events: FakeEventRepository(sampleEvents(_lang)),
    workflows: FakeWorkflowRepository(sampleWorkflows(_lang)),
    eventWorkflows: FakeEventWorkflowRepository(sampleEventWorkflows(_lang)),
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
  }[english]!,
  _ => english,
};

const _lang = String.fromEnvironment('VIDEO');
const _size = Size(440, 956);
const _ratio = 2.0;
const _fps = 30;

/// Silence after each line, before the next scene.
const _gap = 0.7;

/// The frames, piped to ffmpeg as raw RGBA, with a finger drawn where a tap
/// lands.
class _Video {
  _Video(this.tester, this.ffmpeg);

  final WidgetTester tester;
  final Process ffmpeg;
  int frames = 0;
  Offset? _finger;
  int _fingerUntil = 0;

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
    await tester.runAsync(() async {
      final screen = await captureImage(
        find.byType(MaterialApp).evaluate().single,
      );
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..drawImage(screen, Offset.zero, Paint());
      if (finger != null) {
        canvas.drawCircle(
          finger * _ratio,
          22 * _ratio,
          Paint()..color = const Color(0x553A2A2E),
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

  /// The finger shows a beat before the tap and a beat after.
  Future<void> tap(Finder target) async {
    _finger = tester.getCenter(target);
    _fingerUntil = frames + (0.6 * _fps).round();
    await hold(0.25);
    await tester.tap(target);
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

  Future<void> finish() async {
    await tester.runAsync(() async {
      await ffmpeg.stdin.close();
      if (await ffmpeg.exitCode != 0) throw StateError('ffmpeg failed');
    });
  }
}
