/// What a connection shares (#574). Goals are the month's volume and
/// level; activity targets and progress go with them. Tasks: the person
/// who invited may add tasks to this account.
enum ShareItem {
  activityTargets,
  progress,
  aboutMe,
  goals,
  tasks;

  String get stored => switch (this) {
    activityTargets => 'activity_targets',
    progress => 'progress',
    aboutMe => 'about_me',
    goals => 'goals',
    tasks => 'tasks',
  };

  static ShareItem? parse(String value) => switch (value) {
    'activity_targets' => activityTargets,
    'progress' => progress,
    'about_me' => aboutMe,
    'goals' => goals,
    'tasks' => tasks,
    _ => null,
  };
}

/// What accepting an invite shares unless switched off.
const Set<ShareItem> acceptDefaults = {
  ShareItem.goals,
  ShareItem.activityTargets,
  ShareItem.tasks,
};
