import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/core/ui/labeled_field.dart';
import 'package:loomia/features/auth/presentation/widgets/submit_button.dart';
import 'package:loomia/features/sharing/data/sharing_repository.dart';
import 'package:loomia/features/sharing/domain/invite_code.dart';
import 'package:loomia/features/sharing/domain/invite_failure.dart';
import 'package:loomia/features/sharing/domain/share_item.dart';
import 'package:loomia/features/sharing/presentation/share_switches.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class AcceptInvite extends ConsumerStatefulWidget {
  const AcceptInvite({this.initialCode, required this.onAccepted, super.key});

  final String? initialCode;
  final VoidCallback onAccepted;

  @override
  ConsumerState<AcceptInvite> createState() => _AcceptInviteState();
}

class _AcceptInviteState extends ConsumerState<AcceptInvite> {
  final _codeController = TextEditingController();
  String? _normalised;
  String? _mentorName;
  final _items = Set.of(acceptDefaults);
  var _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialCode != null) {
      _codeController.text = widget.initialCode!;
      _normalised = normaliseCode(widget.initialCode!);
      if (_normalised != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _preview());
      }
    }
    _codeController.addListener(_onCodeChanged);
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _onCodeChanged() {
    final normalised = normaliseCode(_codeController.text);
    if (normalised != _normalised) {
      setState(() {
        _normalised = normalised;
        _error = null;
      });
    }
  }

  Future<void> _preview() async {
    if (_normalised == null) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final name = await ref
          .read(sharingRepositoryProvider)
          .previewInvite(_normalised!);
      if (mounted) setState(() => _mentorName = name);
    } catch (e) {
      if (mounted) setState(() => _error = _errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _accept() async {
    if (_normalised == null || _mentorName == null) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await ref
          .read(sharingRepositoryProvider)
          .acceptInvite(_normalised!, _items);
      if (mounted) widget.onAccepted();
    } catch (e) {
      if (mounted) setState(() => _error = _errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Any error, so the spinner always stops.
  String _errorMessage(Object error) {
    final l10n = AppLocalizations.of(context);
    return switch (error) {
      InviteFailure.invalid => l10n.inviteErrorInvalid,
      InviteFailure.own => l10n.inviteErrorOwn,
      InviteFailure.alreadySharing => l10n.inviteErrorAlreadyConnected,
      _ => l10n.authFailureUnknown,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    if (_mentorName != null) {
      return _buildPreview(l10n, theme);
    }

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: l10n.inviteCodeLabel,
            child: TextField(
              controller: _codeController,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              decoration: const InputDecoration(),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            onPressed: _normalised == null || _busy ? null : _preview,
            child: _busy
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n.inviteContinue),
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              _error!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPreview(AppLocalizations l10n, ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _mentorName!.isEmpty
                ? l10n.inviteConnectWithNoName
                : l10n.inviteConnectWith(_mentorName!),
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            _mentorName!.isEmpty
                ? l10n.inviteConnectBodyNoName
                : l10n.inviteConnectBody(_mentorName!),
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          ShareSwitches(
            items: _items,
            name: _mentorName!,
            onChanged: _busy
                ? null
                : (item, on) => setState(() {
                    if (on) {
                      _items.add(item);
                    } else {
                      _items.remove(item);
                    }
                  }),
          ),
          const SizedBox(height: AppSpacing.lg),
          SubmitButton(
            label: l10n.inviteConnect,
            onPressed: _accept,
            busy: _busy,
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              _error!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
