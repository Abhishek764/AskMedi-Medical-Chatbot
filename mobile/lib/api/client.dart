import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'models.dart';
import 'sse.dart';

/// Where the API lives. Override per run:
///   flutter run --dart-define=API_BASE=http://10.0.2.2:8000   (emulator -> your PC)
const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'https://askmedi-hj7z.onrender.com');

/// Keeps the refresh token. The real one uses the Android Keystore / iOS Keychain;
/// tests use [MemoryTokenStore].
abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

class SecureTokenStore implements TokenStore {
  static const _key = 'askmedi_refresh';
  final _storage = const FlutterSecureStorage();
  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);
  @override
  Future<void> clear() => _storage.delete(key: _key);
}

class MemoryTokenStore implements TokenStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String token) async => value = token;
  @override
  Future<void> clear() async => value = null;
}

/// The server could not be reached, or answered with a server error. Not a sign-out:
/// the stored session stays, and the caller should offer a retry.
class ServerUnreachable extends ApiError {
  const ServerUnreachable()
    : super(503, 'unreachable', "Can't reach AskMedi right now. Check your connection and try again.");
}

enum _Refresh { ok, rejected, unreachable }

/// A streamed answer. Call [cancel] to stop it (the stream then ends with an error).
class AnswerStream {
  AnswerStream(this.events, this.cancel);
  final Stream<ChatEvent> events;
  final void Function() cancel;
}

/// Thin client for the /v1 API.
/// - The access token lives only in memory.
/// - The refresh token lives in secure storage and is sent in the request body (no cookies on mobile).
/// - A 401 triggers one refresh, then the request is retried once.
class ApiClient {
  ApiClient({String base = apiBase, http.Client? httpClient, TokenStore? store})
    : _base = base.endsWith('/') ? base.substring(0, base.length - 1) : base,
      _http = httpClient ?? http.Client(),
      _store = store ?? SecureTokenStore();

  final String _base;
  final http.Client _http;
  final TokenStore _store;
  String? _access;
  void Function() onSessionExpired = () {};

  static const _timeout = Duration(seconds: 90); // the free server can take a minute to wake up

  String get base => _base;

  Map<String, String> _headers({bool json = false}) => {
    'Accept': 'application/json',
    if (json) 'Content-Type': 'application/json',
    if (_access != null) 'Authorization': 'Bearer $_access',
  };

  Future<http.Response> _raw(String method, String path, {Object? body}) {
    final req = http.Request(method, Uri.parse('$_base$path'))
      ..headers.addAll(_headers(json: body != null));
    if (body != null) req.body = jsonEncode(body);
    return _http.send(req).then(http.Response.fromStream).timeout(_timeout);
  }

  Future<http.Response> _request(String method, String path, {Object? body}) async {
    var res = await _raw(method, path, body: body);
    if (res.statusCode == 401 && !path.startsWith('/v1/auth/')) {
      switch (await _refresh()) {
        case _Refresh.ok:
          res = await _raw(method, path, body: body);
        case _Refresh.rejected:
          onSessionExpired();
        case _Refresh.unreachable:
          throw const ServerUnreachable();
      }
    }
    if (res.statusCode >= 400) throw _toError(res.statusCode, res.body, res.reasonPhrase);
    return res;
  }

  Future<dynamic> _json(String method, String path, {Object? body}) async {
    final res = await _request(method, path, body: body);
    if (res.statusCode == 204 || res.body.isEmpty) return null;
    return jsonDecode(utf8.decode(res.bodyBytes));
  }

  static ApiError _toError(int status, String body, String? reason) {
    try {
      final err = (jsonDecode(body) as Json)['error'] as Json?;
      return ApiError(
        status,
        err?['code'] as String? ?? 'error',
        err?['message'] as String? ?? reason ?? 'Request failed',
      );
    } catch (_) {
      return ApiError(status, 'error', reason ?? 'Request failed');
    }
  }

  Future<void> _keep(Tokens t) async {
    _access = t.access;
    if (t.refresh.isNotEmpty) await _store.write(t.refresh);
  }

  /// Swap the stored refresh token for a new pair. Concurrent callers share one attempt.
  Future<bool> refresh() async => await _refresh() == _Refresh.ok;

  /// Only a 401 from the server (or no token at all) means the session is over. A timeout,
  /// a dropped connection or a 5xx (the free server asleep) leaves the token where it is.
  Future<_Refresh>? _refreshing;

  Future<_Refresh> _refresh() {
    return _refreshing ??= () async {
      try {
        final token = await _store.read();
        if (token == null) return _Refresh.rejected;
        final res = await _raw('POST', '/v1/auth/refresh', body: {'refresh_token': token});
        if (res.statusCode == 401) {
          await _store.clear();
          return _Refresh.rejected;
        }
        if (res.statusCode != 200) return _Refresh.unreachable;
        await _keep(Tokens.fromJson(jsonDecode(res.body) as Json));
        return _Refresh.ok;
      } catch (_) {
        return _Refresh.unreachable;
      } finally {
        _refreshing = null;
      }
    }();
  }

  /// On app start: sign back in from the stored refresh token, if any.
  /// Returns null only when there is definitely no session. Throws [ServerUnreachable]
  /// when the server can't be asked, so the caller keeps the user's session.
  Future<User?> restoreSession() async {
    switch (await _refresh()) {
      case _Refresh.rejected:
        return null;
      case _Refresh.unreachable:
        throw const ServerUnreachable();
      case _Refresh.ok:
        break;
    }
    try {
      return await me();
    } on ApiError catch (e) {
      if (e.status == 401 || e.status == 403) return null;
      throw const ServerUnreachable();
    } catch (_) {
      throw const ServerUnreachable();
    }
  }

  Future<User> _auth(String path, Map<String, Object> body) async {
    final data = await _json('POST', path, body: body) as Json;
    await _keep(Tokens.fromJson(data['tokens'] as Json));
    return User.fromJson(data['user'] as Json);
  }

  Future<User> login(String email, String password) =>
      _auth('/v1/auth/login', {'email': email, 'password': password});

  Future<User> register(String email, String password) => _auth('/v1/auth/register', {
    'email': email,
    'password': password,
    'age_confirmed': true,
    'accept_disclaimer': true,
  });

  Future<void> logout() async {
    final token = await _store.read();
    try {
      if (token != null) await _raw('POST', '/v1/auth/logout', body: {'refresh_token': token});
    } catch (_) {
      // Signing out locally still works when the server is unreachable.
    } finally {
      _access = null;
      await _store.clear();
    }
  }

  Future<void> requestPasswordReset(String email) =>
      _json('POST', '/v1/auth/request-password-reset', body: {'email': email});

  Future<User> me() async => User.fromJson(await _json('GET', '/v1/users/me') as Json);

  Future<User> consent() async => User.fromJson(
    await _json(
          'POST',
          '/v1/users/me/consent',
          body: {'age_confirmed': true, 'accept_disclaimer': true},
        )
        as Json,
  );

  Future<void> deleteAccount(String password) async {
    await _json('DELETE', '/v1/users/me', body: {'password': password});
    _access = null;
    await _store.clear();
  }

  Future<List<Conversation>> listConversations() async =>
      ((await _json('GET', '/v1/conversations?limit=50')) as List)
          .cast<Json>()
          .map(Conversation.fromJson)
          .toList();

  Future<(Conversation, List<Message>)> getConversation(String id) async {
    final j = await _json('GET', '/v1/conversations/${Uri.encodeComponent(id)}') as Json;
    final messages = (j['messages'] as List? ?? const []).cast<Json>().map(Message.fromJson);
    return (Conversation.fromJson(j), messages.toList());
  }

  Future<Conversation> createConversation() async =>
      Conversation.fromJson(await _json('POST', '/v1/conversations', body: const {}) as Json);

  Future<void> deleteConversation(String id) =>
      _json('DELETE', '/v1/conversations/${Uri.encodeComponent(id)}');

  Future<void> sendFeedback(String messageId, int rating) => _json(
    'POST',
    '/v1/messages/${Uri.encodeComponent(messageId)}/feedback',
    body: {'rating': rating},
  );

  /// Ask a question, or answer a medicine-check question, and stream the reply.
  AnswerStream ask(String conversationId, {String? question, (int, List<String>)? triage}) {
    assert((question == null) != (triage == null), 'pass exactly one of question or triage');
    final client = http.Client();
    final Map<String, Object> body = switch ((question, triage)) {
      (final String q, _) => {'question': q},
      (_, (final int step, final List<String> choices)) => {
        'triage': {'step': step, 'choices': choices},
      },
      _ => throw ArgumentError('pass a question or a triage answer'),
    };
    final path = '/v1/conversations/${Uri.encodeComponent(conversationId)}/messages';

    Future<http.StreamedResponse> send() {
      final req = http.Request('POST', Uri.parse('$_base$path'))
        ..headers.addAll(_headers(json: true))
        ..headers['Accept'] = 'text/event-stream'
        ..body = jsonEncode(body);
      return client.send(req).timeout(_timeout);
    }

    Stream<ChatEvent> events() async* {
      try {
        var res = await send();
        if (res.statusCode == 401) {
          await res.stream.drain<void>();
          switch (await _refresh()) {
            case _Refresh.ok:
              res = await send();
            case _Refresh.rejected:
              onSessionExpired();
              throw const ApiError(401, 'unauthorized', 'Session expired. Please sign in again.');
            case _Refresh.unreachable:
              throw const ServerUnreachable();
          }
        }
        if (res.statusCode >= 400) {
          final text = await res.stream.bytesToString();
          throw _toError(res.statusCode, text, res.reasonPhrase);
        }
        yield* readEvents(res.stream.transform(utf8.decoder));
      } finally {
        client.close();
      }
    }

    return AnswerStream(events(), client.close);
  }
}
