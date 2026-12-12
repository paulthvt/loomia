import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:loomia/app/router/back.dart';
import 'package:loomia/app/router/routes.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/app/theme/app_typography.dart';
import 'package:loomia/core/layout/breakpoints.dart';
import 'package:loomia/core/ui/form_error.dart';
import 'package:loomia/core/ui/loomia_avatar.dart';
import 'package:loomia/core/ui/open_external.dart';
import 'package:loomia/core/ui/section_header.dart';
import 'package:loomia/core/ui/status_bar_scrim.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/auth/domain/account.dart';
import 'package:loomia/features/auth/presentation/account_photo.dart';
import 'package:loomia/features/auth/presentation/auth_failure_copy.dart';
import 'package:loomia/features/bug_reports/presentation/bug_report_mode.dart';
import 'package:loomia/features/contacts/presentation/tags_controller.dart';
import 'package:loomia/features/contacts/presentation/tags_settings.dart';
import 'package:loomia/features/messages/presentation/message_templates_controller.dart';
import 'package:loomia/features/messages/presentation/message_templates_settings.dart';
import 'package:loomia/features/notifications/presentation/notification_settings_form.dart';
import 'package:loomia/features/notifications/presentation/notification_settings_section.dart';
import 'package:loomia/features/notifications/presentation/notifications_controller.dart';
import 'package:loomia/features/settings/presentation/account_settings.dart';
import 'package:loomia/features/settings/presentation/appearance_settings.dart';
import 'package:loomia/features/settings/presentation/language_settings.dart';
import 'package:loomia/features/settings/presentation/settings_action.dart';
import 'package:loomia/features/settings/presentation/widgets/settings_group.dart';
import 'package:loomia/features/settings/presentation/widgets/settings_scroll.dart';
import 'package:loomia/features/sharing/presentation/sharing_controller.dart';
import 'package:loomia/features/sharing/presentation/sharing_page.dart';
import 'package:loomia/features/workflows/presentation/event_workflow_editor.dart';
import 'package:loomia/features/workflows/presentation/workflow_editor.dart';
import 'package:loomia/features/workflows/presentation/workflows_settings.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

enum SettingsSection {
  account,
  language,
  appearance,
  notifications,
  workflows,
  tags,
  messageTemplates,
  sharing,
}

/// The installed app version, major.minor.patch ("0.1.3"): the build number
/// only matters to the stores. Loaded once: it never changes while the app runs.
final _appVersionProvider = FutureProvider<String>(
  (ref) async => (await PackageInfo.fromPlatform()).version,
);

/// The Settings list, and one of its sections.
///
/// Desktop shows both: the list on the left, the open section — Account when
/// none is — on the right. Mobile and tablet show one at a time, each section
/// its own screen; a tablet's rail leaves too little room for two panes.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    this.section,
    this.workflowId,
    this.eventWorkflowId,
    super.key,
  });

  static const double _listWidth = 400;

  final SettingsSection? section;

  /// The workflow open in [SettingsSection.workflows]; null shows the list.
  final String? workflowId;

  /// The event workflow open in [SettingsSection.workflows]; null shows the list.
  final String? eventWorkflowId;

  /// Beside the list on desktop; elsewhere pushed, so back returns to it.
  static void open(BuildContext context, SettingsSection section) {
    final location = switch (section) {
      SettingsSection.account => Routes.settingsAccount,
      SettingsSection.language => Routes.settingsLanguage,
      SettingsSection.appearance => Routes.settingsAppearance,
      SettingsSection.notifications => Routes.settingsNotifications,
      SettingsSection.workflows => Routes.settingsWorkflows,
      SettingsSection.tags => Routes.settingsTags,
      SettingsSection.messageTemplates => Routes.settingsMessageTemplates,
      SettingsSection.sharing => Routes.settingsSharing,
    };
    if (context.screenSize.isDesktop) {
      context.go(location);
    } else {
      context.push(location);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final size = context.screenSize;
    final current = section;

    if (size.isDesktop) {
      final shown = current ?? SettingsSection.account;
      return Scaffold(
        body: SafeArea(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: _listWidth,
                decoration: BoxDecoration(
                  border: Border(
                    right: BorderSide(
                      color: LoomiaColors.of(context).borderSubtle,
                    ),
                  ),
                ),
                child: SettingsScroll(
                  hero: true,
                  title: l10n.settingsTitle,
                  heroFooter: _HeroProfile(
                    selected: shown == SettingsSection.account,
                  ),
                  child: _SettingsList(selected: shown),
                ),
              ),
              Expanded(
                child: _Section(
                  section: shown,
                  workflowId: workflowId,
                  eventWorkflowId: eventWorkflowId,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Mobile reaches the list by push from a top bar; on a tablet it is a rail
    // destination with nothing to go back to. A section always goes back.
    final canGoBack = size.isMobile || current != null;
    void back() => backOr(
      context,
      current == null
          ? Routes.today
          : workflowId == null && eventWorkflowId == null
          ? Routes.settings
          : Routes.settingsWorkflows,
    );
    // The list and Notifications hold back on their hero, which runs under
    // the status bar.
    final hero = current == null || current == SettingsSection.notifications;
    return Scaffold(
      appBar: canGoBack && !hero
          ? AppBar(leading: BackButton(onPressed: back))
          : null,
      body: SafeArea(
        top: !hero,
        // No room once the SafeArea holds the status bar.
        child: StatusBarScrim(
          child: current == null
              ? SettingsScroll(
                  hero: true,
                  title: l10n.settingsTitle,
                  onBack: canGoBack ? back : null,
                  heroFooter: const _HeroProfile(),
                  child: const _SettingsList(),
                )
              : _Section(
                  section: current,
                  workflowId: workflowId,
                  eventWorkflowId: eventWorkflowId,
                  onBack: back,
                ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.section,
    this.workflowId,
    this.eventWorkflowId,
    this.onBack,
  });

  final SettingsSection section;
  final String? workflowId;
  final String? eventWorkflowId;

  /// Back on a section's hero; none on desktop, where the list stays beside.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return switch (section) {
      SettingsSection.account => SettingsScroll(
        title: l10n.settingsSectionAccount,
        child: const AccountSettings(),
      ),
      SettingsSection.language => SettingsScroll(
        title: l10n.settingsSectionLanguage,
        child: const LanguageSettings(),
      ),
      SettingsSection.appearance => SettingsScroll(
        title: l10n.settingsSectionAppearance,
        child: const AppearanceSettings(),
      ),
      SettingsSection.notifications => SettingsScroll(
        hero: true,
        title: l10n.settingsSectionNotifications,
        subtitle: l10n.notificationsSubtitle,
        onBack: onBack,
        child: const NotificationSettingsSection(),
      ),
      SettingsSection.workflows => switch ((workflowId, eventWorkflowId)) {
        (_, final String id) => _WorkflowPane(
          child: EventWorkflowEditor(key: ValueKey(id), id: id),
        ),
        (final String id, null) => _WorkflowPane(
          child: WorkflowEditor(key: ValueKey(id), id: id),
        ),
        (null, null) => SettingsScroll(
          title: l10n.settingsSectionWorkflows,
          child: const WorkflowsSettings(),
        ),
      },
      SettingsSection.tags => SettingsScroll(
        title: l10n.tagsTitle,
        child: const TagsSettings(),
      ),
      SettingsSection.messageTemplates => SettingsScroll(
        title: l10n.messageTemplatesTitle,
        child: const MessageTemplatesSettings(),
      ),
      SettingsSection.sharing => SettingsScroll(
        title: l10n.sharingTitle,
        child: const SharingPage(),
      ),
    };
  }
}

/// On desktop the editor replaces the list in the pane, where the page has
/// no app bar: this one's back returns to the list. Elsewhere the page's
/// own app bar does.
class _WorkflowPane extends StatelessWidget {
  const _WorkflowPane({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!context.screenSize.isDesktop) return child;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: () => backOr(context, Routes.settingsWorkflows),
        ),
      ),
      body: child,
    );
  }
}

/// Whose account this is, on the hero: avatar, name and email in the dark
/// inset panel (white text on the bare gradient is too faint at its light
/// end). Opens Account; on desktop, outlined while Account is open beside.
class _HeroProfile extends ConsumerWidget {
  const _HeroProfile({this.selected = false});

  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    if (account == null) return const SizedBox.shrink();
    final colors = LoomiaColors.of(context);
    final inset = AppTheme.heroInset(context);
    final radius = BorderRadius.circular(AppRadii.card);
    return Semantics(
      selected: selected,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: selected
              ? inset.copyWith(
                  border: Border.all(color: colors.onHero, width: 2),
                )
              : inset,
          child: InkWell(
            borderRadius: radius,
            onTap: () => SettingsPage.open(context, SettingsSection.account),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.ms),
              child: Row(
                children: [
                  LoomiaAvatar(
                    name: account.displayName,
                    size: AvatarSize.header,
                    photo: ref.watch(accountPhotoProvider),
                  ),
                  const SizedBox(width: AppSpacing.ms),
                  Expanded(
                    // One line each: this only says whose account it is; the
                    // full email is on the Account screen.
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.title.copyWith(
                            color: colors.onHero,
                          ),
                        ),
                        if (account.firstName.isNotEmpty)
                          Text(
                            account.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.body.copyWith(
                              color: colors.onHeroQuiet,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: colors.onHero),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Grouped rows, sign out. New settings are new rows in a group.
///
/// Signing out needs no navigation here: the session ends, and the router's
/// redirect takes the user to /welcome.
class _SettingsList extends ConsumerStatefulWidget {
  const _SettingsList({this.selected});

  /// The section open beside the list, on desktop.
  final SettingsSection? selected;

  @override
  ConsumerState<_SettingsList> createState() => _SettingsListState();
}

class _SettingsListState extends ConsumerState<_SettingsList>
    with SettingsAction {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final account = ref.watch(accountProvider);
    final selected = widget.selected;
    final error = failure;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          children: [
            ListTile(
              selected: selected == SettingsSection.workflows,
              leading: const Icon(Icons.route_rounded),
              title: Text(l10n.settingsSectionWorkflows),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () =>
                  SettingsPage.open(context, SettingsSection.workflows),
            ),
            ListTile(
              selected: selected == SettingsSection.tags,
              leading: const Icon(Icons.sell_outlined),
              title: Text(l10n.tagsTitle),
              subtitle: Text(
                l10n.tagsSummary(
                  ref.watch(tagsProvider(account?.email)).value?.length ?? 0,
                ),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => SettingsPage.open(context, SettingsSection.tags),
            ),
            ListTile(
              selected: selected == SettingsSection.messageTemplates,
              leading: const Icon(Icons.chat_bubble_outline_rounded),
              title: Text(l10n.messageTemplatesTitle),
              subtitle: Text(
                l10n.messageTemplatesSummary(
                  ref
                          .watch(messageTemplatesProvider(account?.email))
                          .value
                          ?.length ??
                      0,
                ),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () =>
                  SettingsPage.open(context, SettingsSection.messageTemplates),
            ),
            ListTile(
              selected: selected == SettingsSection.sharing,
              leading: const Icon(Icons.share_outlined),
              title: Text(l10n.sharingTitle),
              subtitle: ref
                  .watch(myShareProvider)
                  .maybeWhen(
                    data: (share) => Text(switch (share?.mentorFirstName) {
                      null => l10n.sharingNotSharing,
                      '' => l10n.sharingConnectedShort,
                      final name => l10n.sharingWith(name),
                    }),
                    orElse: () => null,
                  ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => SettingsPage.open(context, SettingsSection.sharing),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(title: l10n.settingsSectionPreferences),
        SettingsGroup(
          children: [
            ListTile(
              selected: selected == SettingsSection.language,
              leading: const Icon(Icons.translate_rounded),
              title: Text(l10n.settingsSectionLanguage),
              subtitle: Text(
                account?.locale == null
                    ? l10n.settingsLanguageSystem
                    : l10n.languageName,
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => SettingsPage.open(context, SettingsSection.language),
            ),
            ListTile(
              selected: selected == SettingsSection.appearance,
              leading: const Icon(Icons.contrast_rounded),
              title: Text(l10n.settingsSectionAppearance),
              subtitle: Text(
                appearanceLabel(l10n, account?.appearance ?? Appearance.system),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () =>
                  SettingsPage.open(context, SettingsSection.appearance),
            ),
            ListTile(
              selected: selected == SettingsSection.notifications,
              leading: const Icon(Icons.notifications_none_rounded),
              title: Text(l10n.settingsSectionNotifications),
              subtitle: Text(switch (ref
                  .watch(notificationSettingsProvider(account?.email))
                  .value) {
                final s? when s.any => formatSummaryTime(context, s),
                final s? when s.tasks => l10n.notificationsTasks,
                final s? when s.sharing => l10n.notificationsSharing,
                _ => l10n.notificationsOff,
              }),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () =>
                  SettingsPage.open(context, SettingsSection.notifications),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        if (error != null) ...[
          FormError(authFailureCopy(l10n, error)),
          const SizedBox(height: AppSpacing.md),
        ],
        // The site's pages, in the browser: the arrow says it leaves the app.
        SettingsGroup(
          children: [
            for (final (icon, title, page) in [
              (
                Icons.privacy_tip_outlined,
                l10n.settingsPrivacyPolicy,
                '/privacy',
              ),
              (Icons.help_outline_rounded, l10n.settingsHelp, '/support'),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(title),
                trailing: const Icon(Icons.open_in_new_rounded),
                onTap: () => unawaited(
                  openExternal(
                    context,
                    siteUri(Localizations.localeOf(context), page),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        SettingsGroup(
          children: [
            ListTile(
              leading: const Icon(Icons.logout_rounded),
              title: Text(l10n.settingsSignOut),
              onTap: busy ? null : () => run((auth) => auth.signOut()),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        const _VersionFooter(),
        // Room below the last line, so it doesn't sit on the screen's edge.
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }
}

/// The installed version. For a bug reporter, seven taps in a row (each
/// within 2 s of the last) turn bug reports on (#463); for anyone else they
/// do nothing, so the mode can't be found by accident.
class _VersionFooter extends ConsumerStatefulWidget {
  const _VersionFooter();

  @override
  ConsumerState<_VersionFooter> createState() => _VersionFooterState();
}

class _VersionFooterState extends ConsumerState<_VersionFooter> {
  static const _unlockTaps = 7;
  static const _tapWindow = Duration(seconds: 2);

  int _taps = 0;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  void _onTap() {
    if (!(ref.read(accountProvider)?.bugReporter ?? false)) return;
    _reset?.cancel();
    if (++_taps < _unlockTaps) {
      _reset = Timer(_tapWindow, () => _taps = 0);
      return;
    }
    _taps = 0;
    ref.read(bugReportModeProvider.notifier).turnOn();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context).bugReportsOn)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _onTap,
        child: Text(
          // Silent until it resolves; a version footer is non-critical.
          ref
              .watch(_appVersionProvider)
              .maybeWhen(
                data: (version) => l10n.settingsVersion(version),
                orElse: () => '',
              ),
          style: AppTypography.caption.copyWith(
            color: LoomiaColors.of(context).textMuted,
          ),
        ),
      ),
    );
  }
}
