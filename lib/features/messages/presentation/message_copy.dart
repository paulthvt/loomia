import 'package:loomia/features/messages/domain/placeholders.dart';
import 'package:loomia/l10n/app_localizations.dart';

/// The words the editor shows between braces, `{first name}`, for each
/// placeholder stored as `{first_name}`.
Map<MessagePlaceholder, String> placeholderLabels(AppLocalizations l10n) => {
  MessagePlaceholder.firstName: l10n.messagePlaceholderFirstName,
  MessagePlaceholder.fullName: l10n.messagePlaceholderFullName,
  MessagePlaceholder.myFirstName: l10n.messagePlaceholderMyFirstName,
};
