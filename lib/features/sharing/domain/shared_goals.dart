import 'package:loomia/features/goals/domain/month_plan.dart';
import 'package:loomia/features/sharing/domain/share_item.dart';

class MyShare {
  const MyShare({required this.mentorFirstName, required this.items});

  final String mentorFirstName;
  final Set<ShareItem> items;
}

class SharedGoals {
  const SharedGoals({
    required this.memberFirstName,
    required this.items,
    this.plan,
    this.levelNow,
    this.progress,
    this.why,
    this.ownGoal,
  });

  final String memberFirstName;
  final Set<ShareItem> items;
  final MonthPlan? plan;
  final String? levelNow;
  final Progress? progress;
  final String? why;
  final String? ownGoal;

  /// Goals are shared (#574): volume, level, and what goes with them.
  /// Without them the link stays, and the lead's own notes show.
  bool get sharesGoals => items.contains(ShareItem.goals);
}

class AboutMe {
  const AboutMe({this.why, this.ownGoal});

  final String? why;
  final String? ownGoal;
}
