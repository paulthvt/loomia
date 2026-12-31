/// The sample book behind the store screenshots and the videos: people,
/// their history and the calendar, dated from the clock, in English or
/// French ([language]; French copy from the app's own defaults where it has
/// them, docs/superpowers/specs/2026-09-29-workflows-design.md).
library;

import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/contacts/domain/activity.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:loomia/features/workflows/domain/event_workflow.dart';
import 'package:loomia/features/workflows/domain/progress.dart';
import 'package:loomia/features/workflows/domain/workflow.dart';

import 'features/workflows/fake_event_workflow_repository.dart';
import 'features/workflows/fake_workflow_repository.dart';

/// [ago] days since the last tick, at [at] of [workflow]. Steps are due their
/// days after the last tick (FakeWorkflowRepository.samples).
WorkflowPlace place(String workflow, num at, int ago) =>
    (workflowId: workflow, atPosition: at, lastTick: addDays(today(), -ago));

List<Person> sampleBook([String language = 'en']) {
  final t = _in(language);
  return [
    Person(
      id: 'marie',
      name: 'Marie Dupont',
      stage: Stage.prospect,
      prospectStatus: ProspectStatus.thinking,
      // Reserved by ARCEP for fiction (décision 2018-0881): rings nobody.
      // International, so Message offers WhatsApp whatever the region.
      phone: '+33 6 39 98 12 34',
      email: 'marie@example.com',
      needs: t('Gift ideas'),
      bio: t('Nurse'),
      notes: t('Met at the Saturday market. Asked about the autumn range.'),
      stageSince: addDays(today(), -40),
      place: place('samples', 4, 3),
    ),
    Person(
      id: 'sarah',
      name: 'Sarah Martin',
      stage: Stage.prospect,
      prospectStatus: ProspectStatus.interested,
      stageSince: addDays(today(), -9),
      place: place('samples', 2, 4),
    ),
    Person(
      id: 'claire',
      name: 'Claire Dubois',
      stage: Stage.prospect,
      stageSince: addDays(today(), -2),
      place: place('samples', 1, 1),
    ),
    Person(
      id: 'thomas',
      name: 'Thomas Petit',
      stage: Stage.prospect,
      bio: t('Physiotherapist'),
      stageSince: addDays(today(), -12),
      place: place('health', 2, 2),
    ),
    Person(
      id: 'lucas',
      name: 'Lucas Martin',
      stage: Stage.customer,
      products: t('Starter set, Refill'),
      needs: t('Monthly refill'),
      stageSince: addDays(today(), -60),
      place: place('new-customer', 3, 14),
    ),
    Person(
      id: 'camille',
      name: 'Camille Roux',
      stage: Stage.customer,
      stageSince: addDays(today(), -120),
    ),
    Person(
      id: 'antoine',
      name: 'Antoine Girard',
      stage: Stage.prospect,
      prospectStatus: ProspectStatus.notNow,
      stageSince: addDays(today(), -30),
    ),
    Person(
      id: 'helene',
      name: 'Hélène Bernard',
      stage: Stage.team,
      bio: t('Yoga teacher'),
      stageSince: addDays(today(), -6),
      // In Loomia before she joined: Catch up sees her as new.
      createdAt: addDays(today(), -90),
      place: place('getting-started', 2, 5),
    ),
    Person(
      id: 'bruno',
      name: 'Bruno Keller',
      stage: Stage.team,
      stageSince: addDays(today(), -120),
      createdAt: addDays(today(), -300),
    ),
    Person(
      id: 'lea',
      name: 'Léa Fontaine',
      stage: Stage.team,
      stageSince: addDays(today(), -42),
      createdAt: addDays(today(), -100),
    ),
    Person(
      id: 'sophie',
      name: 'Sophie Laurent',
      stage: Stage.team,
      stageSince: addDays(today(), -200),
      createdAt: addDays(today(), -300),
    ),
  ];
}

/// Talks with the team, for when you last talked, and Marie's history.
List<Activity> sampleHistory([String language = 'en']) {
  final t = _in(language);
  return [
    for (final (person, ago, kind, text) in [
      ('marie', 3, ActivityKind.message, t('Sent the samples')),
      ('marie', 10, ActivityKind.note, t('Asked about the autumn range')),
      // Over a month: Catch up sees him as quiet.
      ('bruno', 45, ActivityKind.call, t('Planned the autumn workshop')),
      ('lea', 6, ActivityKind.call, t('Weekly catch-up')),
      ('sophie', 2, ActivityKind.message, t('Shared her first order')),
    ])
      Activity(
        id: '$person-$ago',
        personId: person,
        kind: kind,
        happenedOn: addDays(today(), -ago),
        createdAt: addDays(today(), -ago),
        text: text,
      ),
  ];
}

/// Today's workshop and training, and two more later in the month.
List<CalendarEvent> sampleEvents([String language = 'en']) {
  final t = _in(language);
  final day = today();
  DateTime at(int days, int hour, [int minute = 0]) =>
      DateTime(day.year, day.month, day.day + days, hour, minute);
  return [
    CalendarEvent(
      id: 'e1',
      title: t('Product evening'),
      startsAt: at(0, 19),
      endsAt: at(0, 21),
      place: 'Studio Lumière, Lyon',
    ),
    CalendarEvent(
      id: 'e2',
      title: t('Team catch-up'),
      startsAt: at(0, 14),
      endsAt: at(0, 15),
      link: 'https://meet.google.com/abc-defg-hij',
    ),
    CalendarEvent(
      id: 'e3',
      title: t('Spring open house'),
      startsAt: at(6, 19, 30),
      place: 'Chez Claire',
    ),
    CalendarEvent(id: 'e4', title: t('Workshop'), startsAt: at(13, 19)),
  ];
}

/// The workflows of FakeWorkflowRepository.samples, named in [language].
List<Workflow> sampleWorkflows([String language = 'en']) {
  final t = _in(language);
  return [
    for (final workflow in FakeWorkflowRepository.samples())
      Workflow(
        id: workflow.id,
        stage: workflow.stage,
        name: t(workflow.name),
        isDefault: workflow.isDefault,
        repeats: workflow.repeats,
        next: workflow.next,
        steps: [
          for (final step in workflow.steps)
            WorkflowStep(
              id: step.id,
              position: step.position,
              label: t(step.label),
              days: step.days,
              note: step.note,
              loyaltySetup: step.loyaltySetup,
              eventWorkflowId: step.eventWorkflowId,
              messageTemplateId: step.messageTemplateId,
            ),
        ],
      ),
  ];
}

/// The event workflows of FakeEventWorkflowRepository.samples, in [language].
List<EventWorkflow> sampleEventWorkflows([String language = 'en']) {
  final t = _in(language);
  return [
    for (final workflow in FakeEventWorkflowRepository.samples())
      EventWorkflow(
        id: workflow.id,
        name: t(workflow.name),
        isGroup: workflow.isGroup,
        reportFields: workflow.reportFields,
        color: workflow.color,
        steps: [
          for (final step in workflow.steps)
            EventWorkflowStep(
              id: step.id,
              label: t(step.label),
              days: step.days,
              note: step.note,
            ),
        ],
      ),
  ];
}

/// Three short message templates, in [language]: the starter set's run
/// long for a video.
List<MessageTemplate> sampleTemplates([String language = 'en']) {
  final fr = language == 'fr';
  return [
    MessageTemplate(
      id: 'samples',
      name: fr ? 'Échantillons : premier message' : 'Samples: first message',
      body: fr
          ? 'Coucou {first_name} ! J’aimerais t’envoyer quelques échantillons '
                'à essayer chez toi. Dis-moi ce qui t’intéresse, et je te '
                'choisis les bons.\n\n{my_first_name}'
          : "Hi {first_name}! I'd love to send you a few samples to try at "
                "home. Tell me what you're after, and I'll pick the right "
                'ones for you.\n\n{my_first_name}',
    ),
    MessageTemplate(
      id: 'thanks',
      name: fr ? 'Commande : merci' : 'Order: thank you',
      body: fr
          ? 'Merci pour ta commande, {first_name} ! Dis-moi comment ça se '
                'passe.\n\n{my_first_name}'
          : 'Thank you for your order, {first_name}! Tell me how you get on '
                'with it.\n\n{my_first_name}',
    ),
    MessageTemplate(
      id: 'news',
      name: fr ? 'Nouvelles : prendre des nouvelles' : 'Catch-up: how are you',
      body: fr
          ? 'Coucou {first_name}, comment vas-tu ? Ça fait un moment, '
                'j’aimerais avoir de tes nouvelles.\n\n{my_first_name}'
          : "Hi {first_name}, how are you? It's been a while, I'd love to "
                'hear your news.\n\n{my_first_name}',
    ),
  ];
}

/// The copy of the sample book in [language]; English is the key.
String Function(String) _in(String language) =>
    (text) => language == 'fr' ? _french[text] ?? text : text;

const _french = {
  'Gift ideas': 'Idées cadeaux',
  'Nurse': 'Infirmière',
  'Met at the Saturday market. Asked about the autumn range.':
      "Rencontrée au marché du samedi. Intéressée par la gamme d'automne.",
  'Physiotherapist': 'Kinésithérapeute',
  'Starter set, Refill': 'Coffret découverte, Recharge',
  'Monthly refill': 'Recharge mensuelle',
  'Yoga teacher': 'Prof de yoga',
  'Sent the samples': 'Échantillons envoyés',
  'Asked about the autumn range': 'Questions sur la gamme d’automne',
  'Planned the autumn workshop': 'Atelier d’automne préparé',
  'Weekly catch-up': 'Point hebdo',
  'Shared her first order': 'Première commande partagée',
  'Product evening': 'Soirée découverte',
  'Team catch-up': 'Point d’équipe',
  'Spring open house': 'Portes ouvertes de printemps',
  'Workshop': 'Atelier',
  'Training': 'Formation',
  "Remind everyone it's tomorrow": 'Rappeler à tout le monde que c’est demain',
  'Send a thank-you and the notes': 'Envoyer un merci et les notes',
  'Samples': 'Échantillons',
  'Send a first message': 'Envoyer un premier message',
  'Send the samples': 'Envoyer les échantillons',
  'Samples arrived': 'Échantillons reçus',
  'Ask how the samples went': 'Demander comment ça s’est passé',
  'Follow up': 'Relancer',
  'Health professionals': 'Professionnels de santé',
  'Introduce yourself': 'Se présenter',
  'Share a product sheet': 'Partager une fiche produit',
  'Offer a sample kit': 'Proposer un kit d’échantillons',
  'New customer': 'Nouveau client',
  'Thank them for the order': 'Remercier pour la commande',
  'Order arrived': 'Commande reçue',
  'Check in on the products': 'Prendre des nouvelles des produits',
  'Suggest a refill routine': 'Proposer un réassort régulier',
  'Refill check-in': 'Point réassort',
  'Ask how supplies are going': 'Demander où en sont les réserves',
  'Help with the next order': 'Aider pour la prochaine commande',
  'Getting started': 'Premiers pas',
  'Welcome call': 'Appel de bienvenue',
  'Unboxing call': 'Appel de déballage',
  'First training': 'Première formation',
  'First goal together': 'Premier objectif ensemble',
  'Two-week check-in': 'Point à deux semaines',
};
