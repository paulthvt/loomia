import 'package:flutter/widget_previews.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:loomia/features/messages/presentation/message_sheet.dart';
import 'package:loomia/features/messages/presentation/message_templates_settings.dart';
import 'package:loomia/features/settings/presentation/widgets/settings_scroll.dart';
import 'package:loomia/features/workflows/domain/workflow.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

/// Message templates (#628), for `flutter widget-preview start`. Nothing in
/// the app imports this file.
@Preview(group: 'Messages', name: 'Templates — light', size: Size(390, 844))
Widget messageTemplatesLight() => _app(
  Builder(
    builder: (context) => SettingsScroll(
      title: AppLocalizations.of(context).messageTemplatesTitle,
      child: MessageTemplatesView(
        templates: templatePreviewSamples,
        workflows: [_onboarding],
        onOpen: (_) {},
        onNew: () {},
      ),
    ),
  ),
);

@Preview(
  group: 'Messages',
  name: 'Template editor — light',
  size: Size(390, 844),
)
Widget messageTemplateEditorLight() => _app(
  Align(
    alignment: Alignment.bottomCenter,
    child: TemplateForm(
      template: templatePreviewSamples.first,
      uses: 1,
      onSave: (_, _) async {},
      onDelete: () async {},
    ),
  ),
);

@Preview(group: 'Messages', name: 'Message sheet — light', size: Size(390, 844))
Widget messageSheetLight() => _app(
  Align(
    alignment: Alignment.bottomCenter,
    child: MessageForm(
      person: Person(
        id: 'anais',
        name: 'Anaïs Durand',
        stage: Stage.team,
        stageSince: DateTime(2026, 11, 2),
        phone: '06 12 34 56 78',
      ),
      templates: templatePreviewSamples,
      templateId: 'training',
      myFirstName: 'Pauline',
      step: true,
      region: 'FR',
      onLaunch: (_) async => true,
      onShare: (_) async => true,
      onCopy: (_) async {},
    ),
  ),
);

/// Opened from a contact, no template yet: the list first (#637).
@Preview(
  group: 'Messages',
  name: 'Message sheet, pick — light',
  size: Size(390, 844),
)
Widget messageSheetPickLight() => _app(
  Align(
    alignment: Alignment.bottomCenter,
    child: MessageForm(
      person: Person(
        id: 'anais',
        name: 'Anaïs Durand',
        stage: Stage.team,
        stageSince: DateTime(2026, 11, 2),
        phone: '06 12 34 56 78',
      ),
      templates: templatePreviewSamples,
      myFirstName: 'Pauline',
      region: 'FR',
      onLaunch: (_) async => true,
      onShare: (_) async => true,
      onCopy: (_) async {},
    ),
  ),
);

/// Shared with the step sheet's preview.
const templatePreviewSamples = [
  MessageTemplate(
    id: 'training',
    name: 'Training check-in',
    body:
        'Hi {first_name}! Shall we book your training check-in this week? '
        'Let me know what suits you 😊\n\n{my_first_name}',
  ),
  MessageTemplate(
    id: 'thanks',
    name: 'Thanks for your order',
    body: 'Thanks so much for your order, {first_name}!',
  ),
  MessageTemplate(
    id: 'samples',
    name: 'How are the samples?',
    body: 'Hi {first_name}! Did you get to try the samples?',
  ),
];

final _onboarding = Workflow(
  id: 'onboarding',
  stage: Stage.team,
  name: 'Onboarding',
  isDefault: true,
  steps: const [
    WorkflowStep(
      id: 'o1',
      position: 1,
      label: 'Book the unboxing call',
      days: 0,
    ),
    WorkflowStep(
      id: 'o2',
      position: 2,
      label: 'Give access to the training',
      days: 0,
    ),
    WorkflowStep(
      id: 'o3',
      position: 3,
      label: 'Training check-in',
      days: 7,
      messageTemplateId: 'training',
    ),
  ],
);

Widget _app(Widget body) => ProviderScope(
  overrides: [accountProvider.overrideWith((_) => null)],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    localizationsDelegates: localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: AppTheme.light,
    home: Scaffold(body: SafeArea(child: body)),
  ),
);
