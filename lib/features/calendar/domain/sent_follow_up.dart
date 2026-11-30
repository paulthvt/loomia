/// A follow-up the user sent to a connected teammate (#574): their record
/// of it, on the event. Nothing more is known after sending.
class SentFollowUp {
  const SentFollowUp({
    required this.id,
    required this.eventId,
    required this.title,
    required this.dueOn,
    required this.name,
    required this.sentAt,
  });

  final String id;
  final String eventId;
  final String title;

  /// Local midnight.
  final DateTime dueOn;

  /// The teammate's first name, else the contact's name, when sent.
  final String name;
  final DateTime sentAt;
}

/// Why a send failed. [refused] covers every reason on the other side, on
/// purpose: the sender learns none of them.
enum SendFailure { refused, network }
