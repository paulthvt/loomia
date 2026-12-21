import 'package:intl/intl.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/app/theme/app_typography.dart';
import 'package:loomia/core/business_model/business_model.dart';
import 'package:loomia/core/layout/breakpoints.dart';
import 'package:loomia/core/layout/content_columns.dart';
import 'package:loomia/core/ui/avatar_control.dart';
import 'package:loomia/core/ui/collapsing_hero.dart';
import 'package:loomia/core/ui/fact_row.dart';
import 'package:loomia/core/ui/hero_panel.dart';
import 'package:loomia/core/ui/loomia_avatar.dart';
import 'package:loomia/core/ui/loomia_card.dart';
import 'package:loomia/core/ui/loomia_dialog.dart';
import 'package:loomia/core/ui/loomia_progress_bar.dart';
import 'package:loomia/core/ui/pick_day.dart' as pick_day;
import 'package:loomia/core/ui/section_header.dart';
import 'package:loomia/core/ui/status_bar_scrim.dart';
import 'package:loomia/core/ui/tag_chip.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/contacts/domain/tag.dart';
import 'package:loomia/features/contacts/presentation/edit_person_form.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/features/messages/domain/send_links.dart';
import 'package:loomia/features/settings/presentation/widgets/settings_group.dart';
import 'package:loomia/features/sharing/domain/invite_code.dart';
import 'package:loomia/features/sharing/domain/share_item.dart';
import 'package:loomia/features/sharing/domain/shared_goals.dart';
import 'package:loomia/features/sharing/presentation/contact_sharing_controller.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

Uri? callUri(Person person) {
  final phone = person.phone;
  return phone == null ? null : Uri(scheme: 'tel', path: dialable(phone));
}

typedef _Action = ({
  String label,
  IconData icon,
  VoidCallback onTap,
  String? detail,
});

/// One person: who they are, how to reach them, where it stands, what's next,
/// what you know. A pure view; the page owns saving and navigation.
class ContactDetails extends StatelessWidget {
  /// INFO's column on desktop, beside the rest.
  static const double _factsWidth = 320;

  const ContactDetails({
    required this.person,
    required this.model,
    required this.onStatus,
    required this.onEdit,
    required this.onDelete,
    required this.onLog,
    required this.onMove,
    required this.onChangeWorkflow,
    required this.onPause,
    required this.onResume,
    required this.onLaunch,
    required this.onMessage,
    required this.onRefresh,
    required this.onChoosePhoto,
    required this.onRemovePhoto,
    required this.onLoyalty,
    required this.tags,
    required this.onTags,
    required this.onInvite,
    required this.onStopSharing,
    required this.onAddDate,
    required this.onEditDate,
    this.sharing,
    this.photo,
    this.workflowName,
    this.nextStep,
    this.history,
    this.report,
    this.onBack,
    this.today,
    super.key,
  });

  final Person person;

  /// Back, in the hero; null in the desktop pane.
  final VoidCallback? onBack;

  /// Which words a team member's rank and volume use.
  final BusinessModel model;

  /// The tapped status, or null when the selected one was tapped again.
  final ValueChanged<ProspectStatus?> onStatus;

  /// Called with the part to edit: a section's own, or everything from ⋯.
  final ValueChanged<EditPart> onEdit;

  /// Called once the user has confirmed.
  final VoidCallback onDelete;
  final ValueChanged<Uri> onLaunch;

  /// Opens the Message sheet (#628), for every contact: with no phone it
  /// still copies.
  final VoidCallback onMessage;
  final Future<void> Function() onRefresh;
  final VoidCallback onLog;

  /// Called with the stage picked in ⋯; the page confirms and saves.
  final ValueChanged<Stage> onMove;

  final VoidCallback onChangeWorkflow;
  final VoidCallback onPause;
  final VoidCallback onResume;

  /// Their photo, resolved by the page; null shows initials.
  final ImageProvider? photo;

  /// Opens the picker and saves what comes back. The avatar shows a ring
  /// until it completes.
  final Future<void> Function() onChoosePhoto;

  /// Offered only when they have a photo.
  final Future<void> Function() onRemovePhoto;

  /// Opens the LRP sheet; offered to customers and team members.
  final VoidCallback onLoyalty;

  /// Their tags, resolved and sorted (#332).
  final List<Tag> tags;

  /// Opens the tag sheet.
  final VoidCallback onTags;

  /// What a team member shares, or the invite out to them; null until it
  /// loads, and for anyone not on the team.
  final ContactSharing? sharing;

  /// Opens the invite sheet.
  final VoidCallback onInvite;

  /// Called once the user has confirmed.
  final VoidCallback onStopSharing;

  /// Opens the date sheet to add one, or to edit the one tapped (#670).
  final VoidCallback onAddDate;
  final ValueChanged<PersonDate> onEditDate;

  /// What their dates count from; the device's today when null.
  final DateTime? today;

  /// The current workflow's name, shown beside Change workflow in ⋯.
  final String? workflowName;

  /// The `NEXT STEP` section, between where it stands and what you know.
  final Widget? nextStep;

  /// The `HISTORY` section, below what you know.
  final Widget? history;

  /// Desktop: a report read from the history, in place of the side column.
  final Widget? report;

  List<_Action> _actions(AppLocalizations l10n) => [
    (
      label: l10n.contactLogSomething,
      icon: Icons.edit_note_rounded,
      onTap: onLog,
      detail: null,
    ),
    for (final stage in Stage.values)
      if (stage != person.stage)
        (
          label: moveToLabel(l10n, stage),
          icon: Icons.swap_horiz_rounded,
          onTap: () => onMove(stage),
          detail: null,
        ),
    (
      label: l10n.contactChangeWorkflow,
      icon: Icons.alt_route_rounded,
      onTap: onChangeWorkflow,
      detail: workflowName,
    ),
    if (person.pausedAt == null)
      (
        label: l10n.contactPause,
        icon: Icons.pause_circle_outline_rounded,
        onTap: onPause,
        detail: null,
      )
    else
      (
        label: l10n.contactResume,
        icon: Icons.play_circle_outline_rounded,
        onTap: onResume,
        detail: null,
      ),
    (
      label: l10n.contactEditDetails,
      icon: Icons.edit_outlined,
      onTap: () => onEdit(EditPart.everything),
      detail: null,
    ),
  ];

  /// A sheet on mobile, a menu elsewhere; the same items either way.
  Widget _more(BuildContext context, AppLocalizations l10n) {
    final actions = _actions(l10n);
    final _Action delete = (
      label: l10n.contactDeleteName(firstName(person)),
      icon: Icons.delete_outline_rounded,
      onTap: () => _confirmDelete(context),
      detail: null,
    );
    const icon = Icon(Icons.more_horiz_rounded);

    final style = HeroIconButton.styleOf(context);
    if (context.screenSize.isMobile) {
      return IconButton(
        tooltip: l10n.contactMore,
        icon: icon,
        style: style,
        onPressed: () async {
          final chosen = await showModalBottomSheet<VoidCallback>(
            context: context,
            // Sized to its items, not capped at 9/16 of the screen.
            isScrollControlled: true,
            useSafeArea: true,
            showDragHandle: true,
            builder: (_) => _MoreSheet(
              title: person.name,
              actions: actions,
              delete: delete,
            ),
          );
          // Run once the sheet is gone, from this page's context.
          if (!context.mounted) return;
          chosen?.call();
        },
      );
    }
    final error = Theme.of(context).colorScheme.error;
    return PopupMenuButton<VoidCallback>(
      tooltip: l10n.contactMore,
      icon: icon,
      style: style,
      onSelected: (action) => action(),
      itemBuilder: (context) => [
        for (final action in actions)
          PopupMenuItem(
            value: action.onTap,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(action.label),
                if (action.detail case final detail?)
                  Text(
                    detail,
                    style: TextStyle(color: LoomiaColors.of(context).textMuted),
                  ),
              ],
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: delete.onTap,
          child: Text(delete.label, style: TextStyle(color: error)),
        ),
      ],
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await confirmDestructive(
      context,
      title: l10n.contactDeleteTitle(person.name),
      body: l10n.contactDeleteBody,
      action: l10n.contactDeleteConfirm,
    );
    if (confirmed) onDelete();
  }

  Future<void> _confirmStopSharing(BuildContext context, String name) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await confirmDestructive(
      context,
      title: l10n.contactStopConnectionTitle(name),
      body: l10n.contactStopConnectionBody,
      action: l10n.sharingStopAction,
    );
    if (confirmed) onStopSharing();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = LoomiaColors.of(context);
    final call = callUri(person);
    final email = person.email;
    final status = person.prospectStatus;
    final bio = (l10n.factBio, person.bio, null);
    final facts = [
      (l10n.factConcerns, person.needs, null),
      (l10n.factFavouriteProducts, person.products, null),
      (l10n.factPhone, person.phone, null),
      (
        l10n.factEmail,
        email,
        email == null ? null : Uri(scheme: 'mailto', path: email),
      ),
      (l10n.factInstagram, person.instagram, null),
      (l10n.factAddress, person.address, null),
      (l10n.factNotes, person.notes, null),
    ];

    final desktop = context.screenSize.isDesktop;
    final more = _more(context, l10n);

    // Message white with the primary icon, Call translucent beside it.
    // [width]: each one's least, so two share the row in halves.
    List<Widget> buttons(double width) => [
      FilledButton.icon(
        onPressed: onMessage,
        style: AppTheme.heroPill(context)
            .copyWith(minimumSize: WidgetStatePropertyAll(Size(width, 48))),
        icon: Icon(Icons.chat_bubble_rounded, color: theme.colorScheme.primary),
        label: Text(l10n.contactMessage),
      ),
      if (call != null)
        FilledButton.icon(
          onPressed: () => onLaunch(call),
          style: AppTheme.heroFillPill(context)
              .copyWith(minimumSize: WidgetStatePropertyAll(Size(width, 48))),
          icon: const Icon(Icons.call_rounded),
          label: Text(l10n.contactCall),
        ),
    ];

    // "LRP · Since Oct 2" or "LRP · None", in the action colour: it opens
    // the LRP sheet (#255).
    Widget loyalty() {
      final label = l10n.loyaltyLabel(model.name);
      final since = person.loyaltySince;
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: onLoyalty,
          iconAlignment: IconAlignment.end,
          // 32px, as the SectionHeader action: it sits tight under the
          // chip in Figma, and 32 still clears the 24px minimum target.
          style: TextButton.styleFrom(
            foregroundColor: colors.onHero,
            padding: EdgeInsets.zero,
            minimumSize: const Size(0, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: const Icon(Icons.chevron_right),
          label: Text(switch ((since, person.loyaltyDay)) {
            (null, _) => l10n.contactLoyaltyNone(label),
            (final since?, final day) => switch (since.year ==
                    DateTime.now().year
                ? l10n.contactLoyaltySince(label, since)
                : l10n.contactLoyaltySinceWithYear(label, since)) {
              final line when day != null => l10n.contactLoyaltyRenews(
                line,
                day,
              ),
              final line => line,
            },
          }, style: AppTypography.label),
        ),
      );
    }

    final back = onBack;
    final avatar = AvatarControl(
      name: person.name,
      photo: photo,
      size: AvatarSize.hero,
      ring: colors.onHero,
      onChoose: onChoosePhoto,
      onRemove: person.photoPath == null ? null : onRemovePhoto,
    );
    final identity = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.xs,
        children: [
          Text(
            person.name,
            style: AppTypography.headline.copyWith(color: colors.onHero),
          ),
          Text(
            l10n.contactSince(
              stageLabel(l10n, person.stage),
              person.stageSince.toLocal(),
            ),
            style: AppTypography.body.copyWith(color: colors.onHeroQuiet),
          ),
        ],
      ),
    );
    final backButton = back == null
        ? null
        : BackButton(onPressed: back, style: HeroIconButton.styleOf(context));
    // Phones and tablets: back and ⋯ on a row of their own; the desktop
    // pane puts ⋯ beside the name.
    final topRow = Row(children: [?backButton, const Spacer(), more]);
    final personRow = Row(
      spacing: AppSpacing.md,
      children: [if (desktop) ?backButton, avatar, identity, if (desktop) more],
    );
    final heroRest = [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _StageChip(
                label: stageLabel(l10n, person.stage),
                icon: stageIcon(person.stage),
              ),
              for (final tag in tags)
                TagChip(
                  label: tag.name,
                  color: tag.color,
                  onTap: onTags,
                  onHero: true,
                ),
              TagAction(empty: tags.isEmpty, onTap: onTags, onHero: true),
            ],
          ),
          if (person.stage != Stage.prospect) loyalty(),
        ],
      ),
      LayoutBuilder(
        builder: (context, constraints) {
          // Halves on a phone, at their own width in the desktop pane;
          // stacked when a large text size or a longer translation would
          // not fit, so a label never breaks mid-word.
          final half = desktop
              ? 0.0
              : (constraints.maxWidth - AppSpacing.sm) / 2;
          return OverflowBar(
            spacing: AppSpacing.sm,
            overflowSpacing: AppSpacing.sm,
            children: buttons(half),
          );
        },
      ),
    ];
    final hero = HeroPanel(
      shape: desktop ? HeroShape.band : HeroShape.screenTop,
      gap: AppSpacing.md,
      children: [if (!desktop) topRow, personRow, ...heroRest],
    );

    final whereItStands = [
      if (person.stage == Stage.prospect) ...[
        SectionHeader(title: l10n.contactSectionWhereItStands),
        // Each chip already pads itself to the 48px tap target.
        Theme(
          data: AppTheme.choiceChips(context),
          child: Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final option in ProspectStatus.values)
                ChoiceChip(
                  label: Text(statusLabel(l10n, option)),
                  selected: option == status,
                  onSelected: (_) => onStatus(option == status ? null : option),
                ),
            ],
          ),
        ),
      ],
    ];

    Widget muted(String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(color: colors.textMuted),
      ),
    );
    Widget card(List<Widget> children) => LoomiaCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );

    // The facts with a value.
    List<Widget> known(List<(String, String?, Uri?)> all) => [
      for (final (label, value, link) in all)
        if (value != null)
          FactRow(
            label: label,
            value: value,
            onTap: link == null ? null : () => onLaunch(link),
          ),
    ];

    // Rows under a header that edits them all.
    List<Widget> factsSection(String title, EditPart part, List<Widget> rows) =>
        [
          SectionHeader(
            title: title,
            actionLabel: l10n.contactEdit,
            onAction: () => onEdit(part),
          ),
          card([
            if (rows.isEmpty)
              muted(l10n.contactNothingYet)
            else
              for (final (index, row) in rows.indexed) ...[
                if (index > 0) const Divider(height: 1),
                row,
              ],
          ]),
        ];

    // Sharing shows only while they are on the team, like their aims.
    final sharing = person.stage == Stage.team ? this.sharing : null;
    final shared = sharing?.shared;
    final aboutMeShared = shared?.items.contains(ShareItem.aboutMe) ?? false;
    String? aimingForValue(String? level) =>
        switch ((level, person.targetLevelBy)) {
          (final String level, final DateTime by) => l10n.factAimingForBy(
            level,
            by,
          ),
          (final level, _) => level,
        };

    // What they share, in place of what you typed: never a fallback to your
    // notes, so it stays clear what came from them.
    List<Widget> sharedSection(SharedGoals shared) {
      // Their account may have no first name: the one you know them by.
      final name = shared.memberFirstName.isEmpty
          ? person.name
          : shared.memberFirstName;
      final plan = shared.plan;
      final done = shared.items.contains(ShareItem.progress)
          ? shared.progress
          : null;
      final number = NumberFormat.decimalPattern(l10n.localeName);
      double? ratio(num value, num target) =>
          target > 0 ? value / target : null;
      String written(String? value) => value == null || value.trim().isEmpty
          ? l10n.contactSharedNotWritten(name)
          : value;
      Widget row(String label, String value, [double? progress]) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FactRow(label: label, value: value),
          if (progress != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: LoomiaProgressBar(value: progress),
            ),
        ],
      );

      return [
        SectionHeader(
          // Connected, no goals shared (#574): their own notes stay below.
          title: shared.sharesGoals
              ? l10n.contactSharedBy(name)
              : l10n.contactConnectedWith(name),
          trailing: PopupMenuButton<void>(
            tooltip: l10n.contactMore,
            icon: const Icon(Icons.more_vert_rounded),
            // 32px, as the header's action.
            style: IconButton.styleFrom(
              minimumSize: const Size(32, 32),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            itemBuilder: (_) => [
              PopupMenuItem(
                onTap: () => _confirmStopSharing(context, name),
                child: Text(l10n.sharingStopButton),
              ),
            ],
          ),
        ),
        if (!shared.sharesGoals) ...[
          if (aboutMeShared)
            card([
              row(l10n.factWhy, written(shared.why)),
              row(l10n.factOwnGoal, written(shared.ownGoal)),
            ]),
        ] else
          card([
            // Their level comes from a closed month: none closed yet says so.
            row(
              l10n.factLevelNow(model.name),
              shared.levelNow ?? l10n.contactSharedNotSet(name),
            ),
            if (plan == null)
              muted(l10n.contactSharedNoMonth(name))
            else ...[
              if (aimingForValue(plan.levelTarget) case final level?)
                row(l10n.factAimingFor, level),
              if (plan.ownVolumeTarget case final target?)
                done == null
                    ? row(
                        l10n.goalOwnVolume,
                        l10n.factEachMonthValue(model.name, target),
                      )
                    : row(
                        l10n.goalOwnVolume,
                        l10n.contactSharedVolumeOf(
                          model.name,
                          number.format(done.ownVolume),
                          number.format(target),
                        ),
                        ratio(done.ownVolume, target),
                      ),
              // No bar: team volume is typed at close, never tracked.
              if (plan.teamVolumeTarget case final target?)
                row(
                  l10n.contactSharedTeamVolume,
                  l10n.contactSharedTeamVolumeValue(model.name, target),
                ),
              if (shared.items.contains(ShareItem.activityTargets))
                for (final (label, target, value) in [
                  (
                    l10n.goalNewProspects,
                    plan.prospectsTarget,
                    done?.prospects,
                  ),
                  (
                    l10n.goalNewCustomers,
                    plan.customersTarget,
                    done?.customers,
                  ),
                  (
                    l10n.goalNewTeamMembers,
                    plan.teamMembersTarget,
                    done?.teamMembers,
                  ),
                  (
                    l10n.goalLoyalty(model.name),
                    plan.loyaltyTarget,
                    done?.loyalty,
                  ),
                ])
                  if (target != null)
                    value == null
                        ? row(label, l10n.contactSharedAimsFor(target))
                        : row(
                            label,
                            l10n.contactSharedCountOf(value, target),
                            ratio(value, target),
                          ),
            ],
            if (aboutMeShared) ...[
              row(l10n.factWhy, written(shared.why)),
              row(l10n.factOwnGoal, written(shared.ownGoal)),
            ],
          ]),
      ];
    }

    // Their own aims, in their words: nothing to rank or compare. A rank is a
    // fact they told you, never summed or shown elsewhere. What they share
    // takes the place of the rows it covers; the rest stays yours.
    final aimingFor = person.stage == Stage.team
        ? [
            ...factsSection(
              l10n.contactSectionAimingFor,
              EditPart.aims,
              known([
                if (!aboutMeShared) (l10n.factWhy, person.why, null),
                if (shared == null || !shared.sharesGoals) ...[
                  (l10n.factLevelNow(model.name), person.currentLevel, null),
                  (
                    l10n.factAimingFor,
                    aimingForValue(person.targetLevel),
                    null,
                  ),
                  (
                    l10n.factEachMonth,
                    switch (person.monthlyVolumeTarget) {
                      final double amount => l10n.factEachMonthValue(
                        model.name,
                        amount,
                      ),
                      null => null,
                    },
                    null,
                  ),
                ],
                if (!aboutMeShared) (l10n.factOwnGoal, person.ownGoal, null),
                (l10n.factTimeAvailable, person.timeAvailable, null),
                (l10n.factWouldLoveTo, person.wouldLoveTo, null),
                (l10n.factStrengths, person.strengths, null),
                (l10n.factStuckOn, person.stuckOn, null),
              ]),
            ),
            if (sharing case (shared: null, invite: null)) ...[
              const SizedBox(height: AppSpacing.ms),
              FilledButton.tonal(
                onPressed: onInvite,
                style: AppTheme.tonal(context),
                child: Text(l10n.contactInviteToConnect),
              ),
            ] else if (sharing?.invite case final invite?) ...[
              const SizedBox(height: AppSpacing.ms),
              card([
                Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.sm,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: AppSpacing.xs,
                          children: [
                            Text(
                              l10n.contactInviteSent(formatCode(invite.code)),
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              l10n.contactInviteUntil(
                                invite.expiresAt.toLocal(),
                              ),
                              style: AppTypography.caption.copyWith(
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: onInvite,
                      child: Text(l10n.contactShareAgain),
                    ),
                  ],
                ),
              ]),
            ],
          ]
        : <Widget>[];
    final sharedGoals = shared == null ? <Widget>[] : sharedSection(shared);
    // Bio, their dates and Add a date, then the rest (#670).
    final day = today ?? pick_day.today();
    final whatYouKnow = factsSection(l10n.contactSectionInfo, EditPart.facts, [
      ...known([bio]),
      for (final date in person.dates)
        _DateRow(
          name: dateName(l10n, date),
          line: dateLine(l10n, date, day),
          reminder: date.remindAhead == null
              ? null
              : remindAheadLabel(l10n, date.remindAhead),
          onTap: () => onEditDate(date),
        ),
      _AddRow(label: l10n.dateAdd, onTap: onAddDate),
      ...known(facts),
    ]);

    // Sections with the same gap between each, none above the first.
    List<Widget> spaced(List<List<Widget>> sections) => [
      for (final (index, section)
          in sections.where((section) => section.isNotEmpty).indexed) ...[
        if (index > 0) const SizedBox(height: AppSpacing.lg),
        ...section,
      ],
    ];

    final phoneSections = spaced([
      whereItStands,
      [?nextStep],
      sharedGoals,
      aimingFor,
      whatYouKnow,
      [?history],
    ]);
    // Phone and tablet share one tree, the hero collapsing on a phone only:
    // a rotation keeps what the page holds (#666).
    if (!desktop) {
      // Scrolled, the hero keeps back, who it is, Message and ⋯ in a
      // compact bar; tags, LRP and the buttons slide away (#660).
      return NotificationListener<Notification>(
        // The bar covers the status bar itself: the page's StatusBarScrim
        // would frost the gradient.
        onNotification: context.screenSize.isMobile
            ? StatusBarScrim.hidesScroll
            : (_) => false,
        child: RefreshIndicator(
          onRefresh: onRefresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              CollapsingHero(
                collapses: context.screenSize.isMobile,
                expanded: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.md,
                  children: [topRow, personRow],
                ),
                collapsed: Row(
                  spacing: AppSpacing.sm,
                  children: [
                    ?backButton,
                    LoomiaAvatar(
                      name: person.name,
                      photo: photo,
                      size: AvatarSize.dense,
                    ),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          person.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.titleLarge.copyWith(
                            color: colors.onHero,
                          ),
                        ),
                      ),
                    ),
                    // White with the primary icon, as the Message button.
                    IconButton(
                      tooltip: l10n.contactMessage,
                      onPressed: onMessage,
                      icon: const Icon(Icons.chat_bubble_rounded),
                      style: HeroIconButton.styleOf(context).copyWith(
                        backgroundColor: WidgetStatePropertyAll(colors.onHero),
                        foregroundColor: WidgetStatePropertyAll(
                          theme.colorScheme.primary,
                        ),
                      ),
                    ),
                    more,
                  ],
                ),
                below: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.md,
                  children: heroRest,
                ),
                belowGap: AppSpacing.md,
                body: SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.lg,
                  ),
                  sliver: SliverList.list(children: phoneSections),
                ),
              ),
            ],
          ),
        ),
      );
    }
    // Desktop: a pane beside the list.
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          hero,
          const SizedBox(height: AppSpacing.lg),
          ContentColumns(
            sideWidth: _factsWidth,
            main: spaced([
              whereItStands,
              [?nextStep],
              [?history],
            ]),
            side: [
              ?report,
              if (report == null)
                ...spaced([sharedGoals, aimingFor, whatYouKnow]),
            ],
          ),
        ],
      ),
    );
  }
}

/// One of their dates in Info (#670): its name over the day and age, the
/// reminder at the end when there is one. A tap edits it.
class _DateRow extends StatelessWidget {
  const _DateRow({
    required this.name,
    required this.line,
    required this.reminder,
    required this.onTap,
  });

  final String name;
  final String line;
  final String? reminder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = LoomiaColors.of(context);
    final caption = AppTypography.caption.copyWith(color: colors.textMuted);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          spacing: AppSpacing.sm,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.xs,
                children: [
                  Text(name, style: caption),
                  Text(line, style: Theme.of(context).textTheme.bodyLarge),
                ],
              ),
            ),
            if (reminder case final reminder?)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.xs,
                children: [
                  Icon(
                    Icons.notifications_rounded,
                    size: caption.fontSize,
                    color: colors.textMuted,
                  ),
                  Text(reminder, style: caption),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// "+ Add a date" at the end of the dates, in the SectionHeader action's
/// style ("+ Add a reminder").
class _AddRow extends StatelessWidget {
  const _AddRow({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.add_rounded),
        // Flush with the rows' text; the row is the tap target's height.
        style: AppTheme.sectionAction(context).copyWith(
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
        ),
        label: Text(label),
      ),
    );
  }
}

/// The stage on the hero: a translucent pill, its glyph before the label.
class _StageChip extends StatelessWidget {
  const _StageChip({required this.label, required this.icon});

  final String label;
  final Widget icon;

  @override
  Widget build(BuildContext context) {
    final colors = LoomiaColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.heroFill,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.ms,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.xs,
          children: [
            IconTheme.merge(
              data: IconThemeData(
                color: colors.onHero,
                size: AppTypography.label.fontSize,
              ),
              child: ExcludeSemantics(child: icon),
            ),
            Text(
              label,
              style: AppTypography.label.copyWith(color: colors.onHero),
            ),
          ],
        ),
      ),
    );
  }
}

/// ⋯ on mobile: the person's name, their actions, then Delete apart.
class _MoreSheet extends StatelessWidget {
  const _MoreSheet({
    required this.title,
    required this.actions,
    required this.delete,
  });

  final String title;
  final List<_Action> actions;
  final _Action delete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = theme.colorScheme.error;

    Widget tile(_Action action, {Color? color}) => ListTile(
      leading: Icon(action.icon, color: color),
      title: Text(action.label, style: TextStyle(color: color)),
      // Under the label, not beside it: a long workflow name beside it
      // squeezed the label to a few letters per line (#462).
      subtitle: switch (action.detail) {
        final text? => Text(
          text,
          style: TextStyle(color: LoomiaColors.of(context).textMuted),
        ),
        null => null,
      },
      onTap: () => Navigator.pop(context, action.onTap),
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            SettingsGroup(children: [for (final a in actions) tile(a)]),
            SettingsGroup(children: [tile(delete, color: error)]),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
            ),
          ],
        ),
      ),
    );
  }
}
