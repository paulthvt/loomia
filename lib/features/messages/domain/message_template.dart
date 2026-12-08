/// A message the user sends often (#628): [body] holds the placeholders in
/// their stored form, `{first_name}` (see `MessagePlaceholder`).
class MessageTemplate {
  const MessageTemplate({
    required this.id,
    required this.name,
    required this.body,
  });

  final String id;
  final String name;
  final String body;
}
