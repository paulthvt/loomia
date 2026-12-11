import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/auth/data/captcha.dart';
import 'package:loomia/features/auth/domain/auth_change.dart';
import 'package:loomia/features/auth/domain/auth_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../fake_auth_repository.dart';

/// A repository on a local server that records each auth request's captcha
/// token, and answers each with an error (enough: only the request counts).
Future<(AuthRepository, Map<String, Object?>)> _recording() async {
  final tokens = <String, Object?>{};
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(server.close);
  server.listen((request) async {
    final body = jsonDecode(await utf8.decodeStream(request)) as Map;
    final security = body['gotrue_meta_security'] as Map?;
    tokens[request.uri.path.split('/').last] = security?['captcha_token'];
    request.response
      ..statusCode = 400
      ..headers.contentType = ContentType.json
      ..write(jsonEncode({'code': 'validation_failed', 'msg': 'stop'}));
    await request.response.close();
  });
  final client = SupabaseClient(
    'http://${server.address.host}:${server.port}',
    'publishable',
    // PKCE needs a storage for its verifier; the request is what counts here.
    authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
  );
  addTearDown(client.dispose);
  var n = 0;
  return (
    AuthRepository(client, Captcha(() async => 't${n++}'), _MemoryStorage()),
    tokens,
  );
}

class _MemoryStorage extends GotrueAsyncStorage {
  final values = <String, String>{};

  @override
  Future<String?> getItem({required String key}) async => values[key];

  @override
  Future<void> setItem({required String key, required String value}) async =>
      values[key] = value;

  @override
  Future<void> removeItem({required String key}) async => values.remove(key);
}

const _verifierKey = 'supabase.auth.token-code-verifier';

/// A PKCE repository on a local server that answers each request with the
/// next status in [statuses].
Future<(AuthRepository, _MemoryStorage)> _answering(List<int> statuses) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(server.close);
  var i = 0;
  server.listen((request) async {
    await request.drain<void>();
    final status = statuses[i++];
    // 0: the connection drops before any answer.
    if (status == 0) {
      (await request.response.detachSocket(writeHeaders: false)).destroy();
      return;
    }
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(
        status == 200
            ? '{}'
            : jsonEncode({'error_code': 'over_email_send_rate_limit'}),
      );
    await request.response.close();
  });
  final storage = _MemoryStorage();
  final client = SupabaseClient(
    'http://${server.address.host}:${server.port}',
    'publishable',
    authOptions: AuthClientOptions(pkceAsyncStorage: storage),
  );
  addTearDown(client.dispose);
  return (AuthRepository(client, Captcha(() async => 't'), storage), storage);
}

void main() {
  test('every email call sends its own captcha token', () async {
    final (repository, tokens) = await _recording();
    Future<void> attempt(Future<void> call) =>
        call.then((_) {}, onError: (Object _) {});

    await attempt(repository.signIn(email: 'a@example.com', password: 'x'));
    await attempt(
      repository.signUp(
        email: 'a@example.com',
        password: 'x',
        firstName: 'A',
        language: 'en',
      ),
    );
    await attempt(repository.sendPasswordReset('a@example.com'));
    await attempt(repository.resendConfirmation('a@example.com'));

    expect(tokens.keys, containsAll(['token', 'signup', 'recover', 'resend']));
    expect(tokens.values.toSet(), hasLength(4));
    expect(tokens.values, everyElement(startsWith('t')));
  });

  test('no token means no request', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    var requests = 0;
    server.listen((r) {
      requests++;
      r.response.close();
    });
    final client = SupabaseClient('http://127.0.0.1:${server.port}', 'p');
    addTearDown(client.dispose);
    final repository = AuthRepository(
      client,
      Captcha(() async => throw StateError('600010')),
      _MemoryStorage(),
    );

    await expectLater(
      repository.signIn(email: 'a@example.com', password: 'x'),
      throwsA(AuthFailure.captcha),
    );
    expect(requests, 0);
  });

  test('the fake satisfies the whole repository surface', () {
    final AuthRepository repository = FakeAuthRepository();
    expect(repository.hasSession, isFalse);
  });

  test('a fake records calls and throws what it is told to', () async {
    final fake = FakeAuthRepository()
      ..failWith = AuthFailure.invalidCredentials;

    await expectLater(
      fake.signIn(email: 'pauline@example.com', password: 'hunter22'),
      throwsA(AuthFailure.invalidCredentials),
    );
    expect(fake.calls, ['signIn(pauline@example.com, hunter22)']);
  });

  test('a fake can hold a call in flight', () async {
    final fake = FakeAuthRepository()..gate = Completer<void>();
    var done = false;

    final future = fake.signOut().then((_) => done = true);
    await Future<void>.delayed(Duration.zero);
    expect(done, isFalse);

    fake.gate!.complete();
    await future;
    expect(done, isTrue);
  });

  test('changes is a broadcast stream of domain events', () async {
    final fake = FakeAuthRepository();
    final seen = <AuthChange>[];
    fake.changes.listen(seen.add);

    fake.emit(AuthChange.passwordRecovery);
    await Future<void>.delayed(Duration.zero);

    expect(seen, [AuthChange.passwordRecovery]);
    fake.dispose();
  });

  test('authRepositoryProvider can be overridden with a fake', () {
    final fake = FakeAuthRepository();
    final container = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(fake)],
    );
    addTearDown(container.dispose);

    expect(container.read(authRepositoryProvider), same(fake));
  });

  group('changes on the real client', () {
    late SupabaseClient client;
    late AuthRepository repository;

    setUp(() {
      client = SupabaseClient('http://localhost', 'publishable');
      repository = AuthRepository(
        client,
        Captcha(() async => 'unused'),
        _MemoryStorage(),
      );
    });
    tearDown(() => client.dispose());

    // Offline, every failed background refresh lands on onAuthStateChange
    // (#260); a listener without onError would make each one uncaught.
    test('drops a failed token refresh', () async {
      final errors = <Object>[];
      repository.changes.listen((_) {}, onError: errors.add);

      // ignore: invalid_use_of_internal_member, how gotrue reports it.
      client.auth.notifyException(AuthRetryableFetchException());
      await Future<void>.delayed(Duration.zero);

      expect(errors, isEmpty);
    });

    test('lets any other error through', () async {
      final errors = <Object>[];
      repository.changes.listen((_) {}, onError: errors.add);

      // ignore: invalid_use_of_internal_member, how gotrue reports it.
      client.auth.notifyException(const AuthException('boom'));
      await Future<void>.delayed(Duration.zero);

      expect(errors, hasLength(1));
    });

    // FLUTTER-D: the link of an email older than the stored verifier.
    test(
      'an email link that cannot sign in is an event, not an error',
      () async {
        final seen = <AuthChange>[];
        final errors = <Object>[];
        repository.changes.listen(seen.add, onError: errors.add);

        // ignore: invalid_use_of_internal_member, how supabase_flutter reports it.
        client.auth.notifyException(
          const AuthApiException(
            'code challenge does not match previously saved code verifier',
            statusCode: '400',
            code: 'bad_code_verifier',
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(seen, [AuthChange.linkFailed]);
        expect(errors, isEmpty);
      },
    );

    // Cold start from a link: gotrue may report it before the app listens.
    // The account provider subscribes first, the notice in the same build.
    test('a dead link reported before launch reaches every listener', () async {
      // ignore: invalid_use_of_internal_member, how supabase_flutter reports it.
      client.auth.notifyException(
        const AuthApiException(
          '',
          statusCode: '400',
          code: 'bad_code_verifier',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final account = <AuthChange>[];
      final notice = <AuthChange>[];
      repository.changes.listen(account.add);
      repository.changes.listen(notice.add);
      await Future<void>.delayed(Duration.zero);

      expect(notice, contains(AuthChange.linkFailed));
    });
  });

  group('the verifier of the email in the inbox', () {
    test('survives a refused resend', () async {
      final (repository, storage) = await _answering([200, 429]);

      await repository.sendPasswordReset('a@example.com');
      final sent = storage.values[_verifierKey];
      await expectLater(
        repository.sendPasswordReset('a@example.com'),
        throwsA(AuthFailure.rateLimited),
      );

      expect(sent, isNotNull);
      expect(storage.values[_verifierKey], sent);
    });

    test('is replaced by the next email sent', () async {
      final (repository, storage) = await _answering([200, 200]);

      await repository.resendConfirmation('a@example.com');
      final first = storage.values[_verifierKey];
      await repository.resendConfirmation('a@example.com');

      expect(storage.values[_verifierKey], isNot(first));
    });

    test('stays new when the answer is lost: the email may be out', () async {
      final (repository, storage) = await _answering([200, 0]);

      await repository.resendConfirmation('a@example.com');
      final first = storage.values[_verifierKey];
      await expectLater(
        repository.resendConfirmation('a@example.com'),
        throwsA(AuthFailure.network),
      );

      expect(storage.values[_verifierKey], allOf(isNotNull, isNot(first)));
    });

    test('of a later send survives an earlier one refused', () async {
      final (repository, storage) = await _answering([429, 200]);

      final refused = repository.resendConfirmation('a@example.com');
      final sent = repository.resendConfirmation('a@example.com');
      await expectLater(refused, throwsA(AuthFailure.rateLimited));
      await sent;

      expect(storage.values[_verifierKey], isNotNull);
    });

    test('is none when no email was ever sent', () async {
      final (repository, storage) = await _answering([429]);

      await expectLater(
        repository.resendConfirmation('a@example.com'),
        throwsA(AuthFailure.rateLimited),
      );

      expect(storage.values, isEmpty);
    });
  });
}
