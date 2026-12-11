import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/auth/domain/auth_change.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Says so when an email link couldn't sign the user in (#639). Around the
/// whole app: the link can land on any auth screen.
class LinkFailedNotice extends ConsumerStatefulWidget {
  const LinkFailedNotice({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<LinkFailedNotice> createState() => _LinkFailedNoticeState();
}

class _LinkFailedNoticeState extends ConsumerState<LinkFailedNotice> {
  late final StreamSubscription<AuthChange> _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = ref.read(authRepositoryProvider).changes.listen(
      (change) {
        if (change != AuthChange.linkFailed || !mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).authLinkFailed)),
        );
      },
      // Other errors are reported where the app listens for them.
      onError: (Object _) {},
    );
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
