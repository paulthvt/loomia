import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/loomia_dialog.dart';
import 'package:loomia/core/ui/open_external.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:loomia/features/messages/domain/placeholders.dart';
import 'package:loomia/features/messages/domain/send_links.dart';
import 'package:loomia/features/messages/presentation/message_templates_controller.dart';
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

  Future<void> _pick(String? id) async {
    if (id == _template) return;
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
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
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
    final (mainLabel, mainSend) = sends.first;

    Widget item(String text) => Text(text, overflow: TextOverflow.ellipsis);
    return LoomiaDialog(
      title: l10n.messageTo(firstName(person)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          onPressed: ready ? () => _send(mainSend) : null,
          child: Text(mainLabel),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.ms,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.messageTemplate),
            trailing: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String?>(
                  value: _template,
                  isExpanded: true,
                  style: AppTheme.rowDropdown(context),
                  items: [
                    DropdownMenuItem<String?>(
                      child: item(l10n.messageNoTemplate),
                    ),
                    for (final template in widget.templates)
                      DropdownMenuItem<String?>(
                        value: template.id,
                        child: item(template.name),
                      ),
                  ],
                  onChanged: _sending ? null : (id) => unawaited(_pick(id)),
                ),
              ),
            ),
          ),
          TextField(
            controller: _text,
            autofocus: _template == null,
            minLines: 4,
            maxLines: 10,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: l10n.messageHint),
          ),
          if (sends.length > 1)
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final (label, send) in sends.skip(1))
                  FilledButton.tonal(
                    style: AppTheme.tonal(context),
                    onPressed: ready ? () => _send(send) : null,
                    child: Text(label),
                  ),
              ],
            ),
          if (widget.step)
            Text(
              l10n.messageNothingTicked,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
