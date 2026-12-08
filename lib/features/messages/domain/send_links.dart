/// The digits and `+` of a phone number, which is what `tel:` and `sms:`
/// want.
String dialable(String phone) => phone.replaceAll(RegExp(r'[^\d+]'), '');

/// Calling codes of the regions whose local numbers start with a trunk 0.
// ponytail: trunk-0 regions only; add one when a user's numbers need it.
const _callingCodes = {
  'FR': '33',
  'BE': '32',
  'CH': '41',
  'LU': '352',
  'GB': '44',
};

/// [phone] as `wa.me` wants it: the international number, digits only. A
/// local number (one leading 0) takes [region]'s calling code. Null when
/// that can't be told for sure, so no message opens the wrong chat.
String? whatsappNumber(String phone, String? region) {
  final number = dialable(phone);
  if (number.startsWith('+')) return number.substring(1);
  if (number.startsWith('00')) return number.substring(2);
  final code = _callingCodes[region?.toUpperCase()];
  if (number.startsWith('0') && code != null) {
    return '$code${number.substring(1)}';
  }
  return null;
}

/// Their WhatsApp chat with [text] typed in. [number] from [whatsappNumber].
Uri whatsappUri(String number, String text) =>
    Uri.parse('https://wa.me/$number?text=${Uri.encodeComponent(text)}');

/// Their SMS thread with [text] typed in: iOS reads `&body=`, Android
/// `?body=`.
Uri smsUri(String phone, String text, {required bool ios}) => Uri.parse(
  'sms:${dialable(phone)}${ios ? '&' : '?'}body=${Uri.encodeComponent(text)}',
);
