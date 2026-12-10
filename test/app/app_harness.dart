import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/app.dart';
import 'package:loomia/core/photos/photo_picker.dart';
import 'package:loomia/core/photos/photo_repository.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/auth/domain/account.dart';
import 'package:loomia/features/billing/data/billing.dart';
import 'package:loomia/features/bug_reports/data/bug_report_repository.dart';
import 'package:loomia/features/calendar/data/event_repository.dart';
import 'package:loomia/features/calendar/data/follow_up_repository.dart';
import 'package:loomia/features/contacts/data/activity_repository.dart';
import 'package:loomia/features/contacts/data/people_repository.dart';
import 'package:loomia/features/contacts/data/phone_contacts_repository.dart';
import 'package:loomia/features/contacts/data/tag_repository.dart';
import 'package:loomia/features/goals/data/goals_repository.dart';
import 'package:loomia/features/messages/data/message_template_repository.dart';
import 'package:loomia/features/notifications/data/notifications_repository.dart';
import 'package:loomia/features/notifications/data/push.dart';
import 'package:loomia/features/notifications/presentation/notifications_controller.dart';
import 'package:loomia/features/sharing/data/sharing_repository.dart';
import 'package:loomia/features/tasks/data/task_repository.dart';
import 'package:loomia/features/workflows/data/event_workflow_repository.dart';
import 'package:loomia/features/workflows/data/workflow_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../core/photos/fake_photo_picker.dart';
import '../core/photos/fake_photo_repository.dart';
import '../features/auth/fake_auth_repository.dart';
import '../features/billing/fake_billing.dart';
import '../features/bug_reports/fake_bug_report_repository.dart';
import '../features/calendar/fake_event_repository.dart';
import '../features/calendar/fake_follow_up_repository.dart';
import '../features/contacts/fake_activity_repository.dart';
import '../features/contacts/fake_people_repository.dart';
import '../features/contacts/fake_phone_contacts_repository.dart';
import '../features/contacts/fake_tag_repository.dart';
import '../features/goals/fake_goals_repository.dart';
import '../features/messages/fake_message_template_repository.dart';
import '../features/notifications/fake_notifications_repository.dart';
import '../features/notifications/fake_push.dart';
import '../features/sharing/fake_sharing_repository.dart';
import '../features/tasks/fake_task_repository.dart';
import '../features/workflows/fake_event_workflow_repository.dart';
import '../features/workflows/fake_workflow_repository.dart';

/// The whole app, signed in as Pauline unless [auth] says otherwise, at [size]
/// logical pixels times [pixelRatio]. Returns the container so a
/// test can drive `routerProvider` the way a URL would. With [settle] false it
/// pumps one frame, for a load gated on purpose.
Future<ProviderContainer> pumpLoomia(
  WidgetTester tester, {
  required Size size,
  double pixelRatio = 1,
  FakePeopleRepository? people,
  FakeTagRepository? tags,
  FakeActivityRepository? activities,
  FakeWorkflowRepository? workflows,
  FakeMessageTemplateRepository? messageTemplates,
  FakeEventWorkflowRepository? eventWorkflows,
  FakeGoalsRepository? goals,
  FakeEventRepository? events,
  FakeTaskRepository? tasks,
  FakePhoneContactsRepository? phoneContacts,
  FakeAuthRepository? auth,
  FakePhotoRepository? photos,
  FakePhotoPicker? picker,
  FakePush? push,
  FakeNotificationsRepository? notifications,
  FakeBugReportRepository? bugReports,
  FakeBilling? billing,
  FakeFollowUpRepository? followUps,
  FakeSharingRepository? sharing,
  bool settle = true,
}) async {
  tester.view.physicalSize = size * pixelRatio;
  tester.view.devicePixelRatio = pixelRatio;
  addTearDown(tester.view.reset);
  auth ??= FakeAuthRepository()
    ..session = true
    ..account = const Account(firstName: 'Pauline', email: 'p@example.com');
  addTearDown(auth.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        peopleRepositoryProvider.overrideWithValue(
          people ?? FakePeopleRepository(),
        ),
        tagRepositoryProvider.overrideWithValue(tags ?? FakeTagRepository()),
        activityRepositoryProvider.overrideWithValue(
          activities ?? FakeActivityRepository(),
        ),
        workflowRepositoryProvider.overrideWithValue(
          workflows ?? FakeWorkflowRepository(FakeWorkflowRepository.samples()),
        ),
        messageTemplateRepositoryProvider.overrideWithValue(
          messageTemplates ?? FakeMessageTemplateRepository(),
        ),
        eventWorkflowRepositoryProvider.overrideWithValue(
          eventWorkflows ??
              FakeEventWorkflowRepository(
                FakeEventWorkflowRepository.samples(),
              ),
        ),
        goalsRepositoryProvider.overrideWithValue(
          goals ?? FakeGoalsRepository(),
        ),
        eventRepositoryProvider.overrideWithValue(
          events ?? FakeEventRepository(),
        ),
        taskRepositoryProvider.overrideWithValue(tasks ?? FakeTaskRepository()),
        phoneContactsRepositoryProvider.overrideWithValue(
          phoneContacts ?? FakePhoneContactsRepository(),
        ),
        photoRepositoryProvider.overrideWithValue(
          photos ?? FakePhotoRepository(),
        ),
        photoPickerProvider.overrideWithValue(picker ?? FakePhotoPicker()),
        // No push unless a test passes one: Today's card stays out of the way.
        pushProvider.overrideWithValue(push ?? FakePush(isAvailable: false)),
        billingProvider.overrideWithValue(billing ?? FakeBilling()),
        notificationsRepositoryProvider.overrideWithValue(
          notifications ?? FakeNotificationsRepository(),
        ),
        deviceTimeZoneProvider.overrideWith((ref) => 'Europe/Paris'),
        bugReportRepositoryProvider.overrideWithValue(
          bugReports ?? FakeBugReportRepository(),
        ),
        followUpRepositoryProvider.overrideWithValue(
          followUps ?? FakeFollowUpRepository(),
        ),
        // Only when a test passes one: contact pages keep their default.
        if (sharing != null)
          sharingRepositoryProvider.overrideWithValue(sharing),
      ],
      child: const LoomiaApp(),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return ProviderScope.containerOf(tester.element(find.byType(LoomiaApp)));
}
