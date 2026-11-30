import 'package:loomia/features/settings/presentation/widgets/settings_group.dart';
import 'package:loomia/features/sharing/domain/share_item.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// What a connection shares, one switch each, as accepting an invite and
/// the Sharing page show it. Activity targets and progress need goals:
/// greyed while goals are off, their values kept. [onChanged] null: all
/// greyed (a write is in flight). [name] empty: the copy goes without.
class ShareSwitches extends StatelessWidget {
  const ShareSwitches({
    required this.items,
    required this.name,
    required this.onChanged,
    super.key,
  });

  final Set<ShareItem> items;
  final String name;
  final void Function(ShareItem item, bool on)? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final goals = items.contains(ShareItem.goals);
    Widget tile(ShareItem item, String title, {bool enabled = true}) =>
        SwitchListTile(
          title: Text(title),
          value: items.contains(item),
          onChanged: switch (onChanged) {
            final change? when enabled => (on) => change(item, on),
            _ => null,
          },
        );
    return SettingsGroup(
      children: [
        tile(ShareItem.goals, l10n.shareItemGoals),
        tile(
          ShareItem.activityTargets,
          l10n.shareItemActivityTargets,
          enabled: goals,
        ),
        tile(ShareItem.progress, l10n.shareItemProgress, enabled: goals),
        tile(ShareItem.aboutMe, l10n.shareItemAboutMe),
        tile(
          ShareItem.tasks,
          name.isEmpty ? l10n.shareItemTasksNoName : l10n.shareItemTasks(name),
        ),
      ],
    );
  }
}
