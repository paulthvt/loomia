import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/contacts/domain/search_key.dart';
import 'package:loomia/features/messages/data/message_template_repository.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:loomia/features/workflows/presentation/workflows_controller.dart';

/// One account's message templates (#628),
/// `messageTemplatesProvider(account?.email)`, sorted by [searchKey] of the
/// name. Keyed by account like `peopleProvider`. No automatic retry.
final messageTemplatesProvider =
    AsyncNotifierProvider.family<
      MessageTemplatesController,
      List<MessageTemplate>,
      String?
    >(MessageTemplatesController.new, retry: (error, _) => null);

class MessageTemplatesController extends AsyncNotifier<List<MessageTemplate>> {
  MessageTemplatesController(this.owner);

  /// The email of the account; null when signed out.
  final String? owner;

  @override
  Future<List<MessageTemplate>> build() async {
    final repository = ref.watch(messageTemplateRepositoryProvider);
    if (owner == null) return const [];
    // The starter set links to the default steps, so those must exist first.
    await ref.watch(workflowsProvider(owner).future);
    final seeded = await repository.seed(
      seedLanguage(ref.read(accountProvider)?.locale),
    );
    // The steps loaded before their starter templates linked to them.
    if (seeded && ref.mounted) ref.invalidate(workflowsProvider(owner));
    return sortedTemplates(await repository.list());
  }

  /// Runs [write], then reloads, the workflows too: a delete clears the
  /// steps using it. Rethrows its `PeopleFailure`.
  Future<T> edit<T>(
    Future<T> Function(MessageTemplateRepository repository) write,
  ) async {
    final result = await write(ref.read(messageTemplateRepositoryProvider));
    if (ref.mounted) {
      ref
        ..invalidateSelf()
        ..invalidate(workflowsProvider(owner));
    }
    return result;
  }
}

List<MessageTemplate> sortedTemplates(Iterable<MessageTemplate> templates) =>
    [...templates]
      ..sort((a, b) => searchKey(a.name).compareTo(searchKey(b.name)));

MessageTemplate? findTemplate(List<MessageTemplate> all, String? id) =>
    id == null ? null : all.where((t) => t.id == id).firstOrNull;

/// The signed-in account's templates; empty while loading or failed, so a
/// screen never waits on them.
List<MessageTemplate> watchMessageTemplates(WidgetRef ref) =>
    ref
        .watch(messageTemplatesProvider(ref.watch(accountProvider)?.email))
        .value ??
    const [];

/// [MessageTemplatesController.edit] on the signed-in account, read at call
/// time.
Future<T> editMessageTemplates<T>(
  WidgetRef ref,
  Future<T> Function(MessageTemplateRepository repository) write,
) => ref
    .read(messageTemplatesProvider(ref.read(accountProvider)?.email).notifier)
    .edit(write);
