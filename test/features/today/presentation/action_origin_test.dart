import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/today/presentation/action_origin.dart';
import 'package:loomia/l10n/app_localizations_en.dart';

Task _task({String? eventId, String? fromName}) => Task(
  id: 't1',
  title: 'Send the guide',
  note: null,
  dueOn: DateTime(2026, 11, 11),
  doneOn: null,
  createdAt: DateTime(2026, 11, 10),
  eventId: eventId,
  fromName: fromName,
);

void main() {
  setUpAll(() => initializeDateFormatting('en'));
  final l10n = AppLocalizationsEn();
  final today = DateTime(2026, 11, 20);
  final events = {
    'e1': CalendarEvent(
      id: 'e1',
      title: 'Mentoring Cécile',
      startsAt: DateTime(2026, 11, 10, 15),
    ),
  };

  test('the event it was written from', () {
    expect(
      taskOrigin(l10n, _task(eventId: 'e1'), events, today),
      'Mentoring Cécile · November 10',
    );
  });

  test('who sent it wins over an event', () {
    expect(
      taskOrigin(
        l10n,
        _task(eventId: 'e1', fromName: 'Pauline'),
        events,
        today,
      ),
      'From Pauline',
    );
  });

  test('deleted event: no origin', () {
    expect(taskOrigin(l10n, _task(eventId: 'gone'), events, today), isNull);
  });

  test('written by hand: no origin', () {
    expect(taskOrigin(l10n, _task(), events, today), isNull);
  });
}
