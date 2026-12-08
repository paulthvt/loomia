/// What a template can say about the person and the user (#628). Stored as
/// [token] whatever the language; the editor shows a localised label.
enum MessagePlaceholder {
  firstName('first_name'),
  fullName('full_name'),
  myFirstName('my_first_name');

  const MessagePlaceholder(this.key);

  final String key;

  String get token => '{$key}';
}

final _spaces = RegExp(r' {2,}');

/// [body] with every placeholder replaced. An empty value leaves no double
/// space and no trailing blank line; unknown `{…}` text stays as typed.
String fillTemplate(
  String body, {
  required String firstName,
  required String fullName,
  required String myFirstName,
}) {
  final values = {
    MessagePlaceholder.firstName: firstName,
    MessagePlaceholder.fullName: fullName,
    MessagePlaceholder.myFirstName: myFirstName,
  };
  var text = body;
  for (final MapEntry(:key, :value) in values.entries) {
    text = text.replaceAll(key.token, value.trim());
  }
  return text
      .replaceAll(_spaces, ' ')
      .split('\n')
      .map((line) => line.trimRight())
      .join('\n')
      .trimRight();
}

/// [stored] as the editor shows it: `{first_name}` becomes `{prénom}` for
/// [labels] (words without braces).
String toShown(String stored, Map<MessagePlaceholder, String> labels) {
  var text = stored;
  for (final MapEntry(:key, :value) in labels.entries) {
    text = text.replaceAll(key.token, '{$value}');
  }
  return text;
}

/// The reverse of [toShown]. Longest label first, so one label inside
/// another never matches early.
String toStored(String shown, Map<MessagePlaceholder, String> labels) {
  final byLength = [...labels.entries]
    ..sort((a, b) => b.value.length.compareTo(a.value.length));
  var text = shown;
  for (final MapEntry(:key, :value) in byLength) {
    text = text.replaceAll('{$value}', key.token);
  }
  return text;
}
