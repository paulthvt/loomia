import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/layout/breakpoints.dart';
import 'package:loomia/core/ui/loomia_dialog.dart';
import 'package:loomia/core/ui/open_external.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:loomia/features/messages/domain/placeholders.dart';
import 'package:loomia/features/messages/domain/send_links.dart';
import 'package:loomia/features/messages/presentation/message_templates_controller.dart';
import 'package:loomia/features/settings/presentation/widgets/settings_group.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// Writes a message to [person] (#628), filled from [templateId] when given,
/// and sends it through WhatsApp, SMS, another app, or the clipboard.
/// [step]: opened from a workflow step, which sending never ticks.
Future<void> showMessageSheet(
  BuildContext context,
  Person person, {
  String? templateId,
  bool step = false,
}) => LoomiaDialog.show<void>(
  context,
  (_) => Consumer(
    builder: (context, ref, _) => MessageForm(
      person: person,
      templates: watchMessageTemplates(ref),
      templateId: templateId,
      myFirstName: ref.watch(accountProvider)?.firstName ?? '',
      step: step,
      web: kIsWeb,
      ios: defaultTargetPlatform == TargetPlatform.iOS,
      region: PlatformDispatcher.instance.locale.countryCode,
      onLaunch: (uri) => openExternal(context, uri),
      // ponytail: no sharePositionOrigin, so on iPad the popover anchors at
      // the screen's centre; pass the button's box if that ever bothers.
      onShare: (text) async =>
          (await SharePlus.instance.share(ShareParams(text: text))).status !=
          ShareResultStatus.dismissed,
      onCopy: (text) => Clipboard.setData(ClipboardData(text: text)),
    ),
  ),
);

/// Message (tonal) on a step's card, here and on Today (#628). Null
/// disables it.
Widget messageButton(
  BuildContext context, {
  required VoidCallback? onPressed,
}) => FilledButton.tonal(
  style: AppTheme.tonal(context),
  onPressed: onPressed,
  child: Text(AppLocalizations.of(context).contactMessage),
);

/// The sheet itself, fed what it needs: also what tests and the preview
/// show. Closes once sent; edits are never saved back to the template.
class MessageForm extends StatefulWidget {
  const MessageForm({
    required this.person,
    required this.templates,
    required this.myFirstName,
    required this.onLaunch,
    required this.onShare,
    required this.onCopy,
    this.templateId,
    this.step = false,
    this.web = false,
    this.ios = false,
    this.region,
    super.key,
  });

  final Person person;
  final List<MessageTemplate> templates;

  /// Picked when it opens; null opens blank.
  final String? templateId;

  /// The user's, for `{my_first_name}`.
  final String myFirstName;
  final bool step;

  /// The web has no WhatsApp, SMS or share sheet to open: Copy only.
  final bool web;

  /// Which SMS link form the phone reads.
  final bool ios;

  /// The phone's region, for a local number's calling code.
  final String? region;

  /// Both say whether it went out: false (no app, share sheet dismissed)
  /// keeps the sheet open with the text.
  final Future<bool> Function(Uri uri) onLaunch;
  final Future<bool> Function(String text) onShare;
  final Future<void> Function(String text) onCopy;

  @override
  State<MessageForm> createState() => _MessageFormState();
}

class _MessageFormState extends State<MessageForm> {
  late String? _template = findTemplate(
    widget.templates,
    widget.templateId,
  )?.id;
  late final TextEditingController _text;

  /// What the picked template filled in, to tell an edit from none.
  late String _untouched;
  bool _sending = false;

  /// On the template list: opened with none (#637), or back from Change.
  /// Decided once: templates arriving later never hide a sheet already
  /// open on the text.
  late bool _listing = widget.templateId == null && widget.templates.isNotEmpty;

  /// The list was opened from the text: Back returns to it.
  bool _changing = false;

  /// Blank message was picked: the keyboard comes up.
  bool _focus = false;

  @override
  void initState() {
    super.initState();
    _untouched = _filled(_template);
    _text = TextEditingController(text: _untouched);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String _filled(String? id) => switch (findTemplate(widget.templates, id)) {
    null => '',
    final template => fillTemplate(
      template.body,
      firstName: firstName(widget.person),
      fullName: widget.person.name.trim(),
      myFirstName: widget.myFirstName,
    ),
  };

  /// [id] (null: Blank message) fills the text, the same one again too,
  /// asking first when that would replace an edit. Back keeps it instead.
  /// Stays on the list when the user says no.
  Future<void> _pick(String? id) async {
    final l10n = AppLocalizations.of(context);
    final typed = _text.text.trim();
    if (typed.isNotEmpty && _text.text != _untouched) {
      final replace = await confirmDestructive(
        context,
        title: l10n.messageReplaceTitle,
        body: l10n.messageReplaceBody,
        action: l10n.messageReplace,
      );
      if (!replace || !mounted) return;
    }
    setState(() {
      _template = id;
      _text.text = _untouched = _filled(id);
      _focus = id == null;
      _listing = _changing = false;
    });
  }

  Future<void> _send(Future<bool> Function(String text) send) async {
    final text = _text.text.trim();
    if (_sending || text.isEmpty) return;
    setState(() => _sending = true);
    final navigator = Navigator.of(context);
    var sent = false;
    try {
      sent = await send(text);
    } finally {
      if (mounted) {
        if (sent) {
          navigator.pop();
        } else {
          setState(() => _sending = false);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) => _listing && widget.templates.isNotEmpty
      ? _list(context)
      : _write(context);

  /// Blank message, then each template with its first line filled in.
  Widget _list(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    Widget line(String text) =>
        Text(text, maxLines: 1, overflow: TextOverflow.ellipsis);
    return LoomiaDialog(
      title: l10n.messageTo(firstName(widget.person)),
      body: l10n.messagePickTemplate,
      actions: [
        TextButton(
          onPressed: _changing
              ? () => setState(() => _listing = _changing = false)
              : () => Navigator.pop(context),
          child: Text(
            _changing ? material.backButtonTooltip : material.cancelButtonLabel,
          ),
        ),
      ],
      child: SettingsGroup(
        children: [
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(l10n.messageBlank),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => unawaited(_pick(null)),
          ),
          for (final template in widget.templates)
            ListTile(
              // Names lead with their topic and run long: two lines.
              title: Text(
                template.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: line(_filled(template.id).split('\n').first),
              subtitleTextStyle: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => unawaited(_pick(template.id)),
            ),
        ],
      ),
    );
  }

  Widget _split(
    List<(String, Future<bool> Function(String))> sends,
    bool ready,
  ) => _SplitSend(
    sends: sends,
    onSend: ready ? (send) => unawaited(_send(send)) : null,
  );

  Widget _write(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final person = widget.person;
    final phone = widget.web ? null : person.phone;
    final whatsapp = phone == null
        ? null
        : whatsappNumber(phone, widget.region);
    final instagram = person.instagram?.trim();
    final messenger = ScaffoldMessenger.maybeOf(context);
    final ready = !_sending && _text.text.trim().isNotEmpty;

    Future<bool> copy(String text) async {
      await widget.onCopy(text);
      messenger?.showSnackBar(SnackBar(content: Text(l10n.messageCopied)));
      if (phone == null && instagram != null && instagram.isNotEmpty) {
        final handle = instagram.startsWith('@')
            ? instagram.substring(1)
            : instagram;
        await widget.onLaunch(Uri.https('instagram.com', '/$handle'));
      }
      return true;
    }

    // Main first, then the others in this order.
    final sends = <(String, Future<bool> Function(String))>[
      if (whatsapp != null)
        (
          l10n.messageWhatsApp,
          (text) => widget.onLaunch(whatsappUri(whatsapp, text)),
        ),
      if (phone != null && whatsapp == null)
        (l10n.messageOtherApp, widget.onShare),
      if (phone != null)
        (
          l10n.messageSms,
          (text) => widget.onLaunch(smsUri(phone, text, ios: widget.ios)),
        ),
      if (phone == null) (l10n.messageCopy, copy),
      if (!widget.web && (phone == null || whatsapp != null))
        (l10n.messageOtherApp, widget.onShare),
      if (phone != null) (l10n.messageCopy, copy),
    ];
    final template = findTemplate(widget.templates, _template);

    return LoomiaDialog(
      title: l10n.messageTo(firstName(person)),
      // One row: Cancel at the start, the send as wide as its label at the
      // end, instead of each taking half a phone's width.
      actions: [
        Row(
          mainAxisSize: context.screenSize.isMobile
              ? MainAxisSize.max
              : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          spacing: AppSpacing.sm,
          children: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(material.cancelButtonLabel),
            ),
            Flexible(child: _split(sends, ready)),
          ],
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.ms,
        children: [
          if (widget.templates.isNotEmpty)
            Row(
              children: [
                Flexible(
                  child: Text(
                    l10n.messageTemplateIs(
                      template?.name ?? l10n.messageNoTemplate,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _sending
                      ? null
                      : () => setState(() => _listing = _changing = true),
                  child: Text(l10n.messageChange),
                ),
              ],
            ),
          TextField(
            controller: _text,
            autofocus: _focus || widget.templates.isEmpty,
            minLines: 4,
            maxLines: 10,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: l10n.messageHint),
          ),
          if (widget.step)
            Text(
              l10n.messageNothingTicked,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

/// The main send, and a ⌄ with the rest when there is any (#637). Null
/// [onSend] disables both.
class _SplitSend extends StatefulWidget {
  const _SplitSend({required this.sends, required this.onSend});

  final List<(String, Future<bool> Function(String))> sends;
  final ValueChanged<Future<bool> Function(String)>? onSend;

  @override
  State<_SplitSend> createState() => _SplitSendState();
}

class _SplitSendState extends State<_SplitSend> {
  /// The menu is up: the ⌄ points up.
  bool _open = false;

  /// The rest, growing up from the ⌄ with a gap, right edges aligned.
  Future<void> _more(BuildContext arrowContext) async {
    final onSend = widget.onSend;
    if (onSend == null) return;
    final box = arrowContext.findRenderObject()! as RenderBox;
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final arrow = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
    final rest = widget.sends.skip(1).toList();
    setState(() => _open = true);
    final picked = await showGeneralDialog<int>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (context, _, _) => Stack(
        children: [
          Positioned(
            right: overlay.size.width - arrow.right,
            bottom: overlay.size.height - arrow.top + AppSpacing.sm,
            child: _SendMenu(labels: [for (final (label, _) in rest) label]),
          ),
        ],
      ),
      transitionBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SizeTransition(
            sizeFactor: curved,
            // Bottom-anchored: it unrolls up, out of the button.
            alignment: AlignmentDirectional.bottomEnd,
            child: child,
          ),
        );
      },
    );
    if (mounted) setState(() => _open = false);
    if (picked != null) onSend(rest[picked].$2);
  }

  @override
  Widget build(BuildContext context) {
    final onSend = widget.onSend;
    final sends = widget.sends;
    final (label, send) = sends.first;
    final main = FilledButton(
      style: sends.length > 1 ? AppTheme.splitStart(context) : null,
      onPressed: onSend == null ? null : () => onSend(send),
      child: Text(label, overflow: TextOverflow.ellipsis),
    );
    if (sends.length == 1) return main;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.xs / 2,
      children: [
        Flexible(child: main),
        Builder(
          builder: (arrowContext) => Tooltip(
            message: AppLocalizations.of(context).messageMore,
            child: FilledButton(
              style: AppTheme.splitEnd(context),
              onPressed: onSend == null
                  ? null
                  : () => unawaited(_more(arrowContext)),
              child: AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: const Duration(milliseconds: 180),
                child: const Icon(Icons.expand_more_rounded),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The card of the ⌄ menu, in the app's popup menu style; pops the index
/// of the label tapped.
class _SendMenu extends StatelessWidget {
  const _SendMenu({required this.labels});

  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final menu = Theme.of(context).popupMenuTheme;
    return Material(
      color: menu.color,
      shape: menu.shape,
      elevation: menu.elevation ?? AppSpacing.xs,
      shadowColor: menu.shadowColor,
      surfaceTintColor: menu.surfaceTintColor,
      clipBehavior: Clip.antiAlias,
      child: IntrinsicWidth(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, label) in labels.indexed)
                ListTile(
                  title: Text(label, style: menu.textStyle),
                  onTap: () => Navigator.pop(context, index),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
