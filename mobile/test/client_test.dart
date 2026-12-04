import 'dart:convert';

import 'package:askmedi/api/client.dart';
import 'package:askmedi/api/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _user = {
  'id': 'u1',
  'email': 'a@b.co',
  'role': 'public',
  'email_verified': false,
  'consent_required': false,
  'created_at': '2026-12-03T00:00:00Z',
};

Map<String, Object> _tokens(String access, String refresh) => {
  'access_token': access,
  'refresh_token': refresh,
  'token_type': 'bearer',
  'expires_in': 900,
};

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

void main() {
  test('login keeps the refresh token in the store and sends the access token', () async {
    final store = MemoryTokenStore();
    final seen = <String, String?>{};
    final api = ApiClient(
      base: 'https://api.test',
      store: store,
      httpClient: MockClient((req) async {
        seen[req.url.path] = req.headers['Authorization'];
        return switch (req.url.path) {
          '/v1/auth/login' => _json({'user': _user, 'tokens': _tokens('A1', 'R1')}),
          '/v1/users/me' => _json(_user),
          _ => http.Response('', 404),
        };
      }),
    );
    final user = await api.login('a@b.co', 'secret-password');
    expect(user.email, 'a@b.co');
    expect(store.value, 'R1');
    await api.me();
    expect(seen['/v1/users/me'], 'Bearer A1');
  });

  test('a 401 refreshes once with the body token, then retries', () async {
    final store = MemoryTokenStore()..value = 'R1';
    var meCalls = 0;
    String? refreshBody;
    final api = ApiClient(
      base: 'https://api.test',
      store: store,
      httpClient: MockClient((req) async {
        switch (req.url.path) {
          case '/v1/auth/refresh':
            refreshBody = req.body;
            return _json(_tokens('A2', 'R2'));
          case '/v1/users/me':
            meCalls++;
            return req.headers['Authorization'] == 'Bearer A2'
                ? _json(_user)
                : _json({'error': {'code': 'unauthorized', 'message': 'no'}}, 401);
        }
        return http.Response('', 404);
      }),
    );
    final user = await api.me();
    expect(user.id, 'u1');
    expect(meCalls, 2);
    expect(jsonDecode(refreshBody!), {'refresh_token': 'R1'});
    expect(store.value, 'R2', reason: 'rotated token is stored');
  });

  test('a rejected refresh clears the store and reports the session expired', () async {
    final store = MemoryTokenStore()..value = 'old';
    var expired = false;
    final api = ApiClient(
      base: 'https://api.test',
      store: store,
      httpClient: MockClient((req) async => _json({'error': {'code': 'invalid_refresh', 'message': 'Session expired.'}}, 401)),
    )..onSessionExpired = () => expired = true;
    await expectLater(api.listConversations(), throwsA(isA<ApiError>()));
    expect(expired, isTrue);
    expect(store.value, isNull);
  });

  test('API errors carry the server message', () async {
    final api = ApiClient(
      base: 'https://api.test',
      store: MemoryTokenStore(),
      httpClient: MockClient((_) async => _json({'error': {'code': 'invalid_credentials', 'message': 'Wrong email or password.'}}, 401)),
    );
    await expectLater(
      api.login('a@b.co', 'x'),
      throwsA(isA<ApiError>().having((e) => e.message, 'message', 'Wrong email or password.')),
    );
  });

  test('restoreSession keeps the stored token when the server is unreachable', () async {
    final store = MemoryTokenStore()..value = 'R1';
    final api = ApiClient(
      base: 'https://api.test',
      store: store,
      httpClient: MockClient((_) async => throw http.ClientException('no route')),
    );
    await expectLater(api.restoreSession(), throwsA(isA<ServerUnreachable>()));
    expect(store.value, 'R1', reason: 'a dead network is not a sign-out');
  });

  test('restoreSession keeps the stored token when the server answers 5xx', () async {
    final store = MemoryTokenStore()..value = 'R1';
    final api = ApiClient(
      base: 'https://api.test',
      store: store,
      httpClient: MockClient((_) async => http.Response('waking', 503)),
    );
    await expectLater(api.restoreSession(), throwsA(isA<ServerUnreachable>()));
    expect(store.value, 'R1');
  });

  test('restoreSession returns null and clears the token only on a 401', () async {
    final store = MemoryTokenStore()..value = 'R1';
    final api = ApiClient(
      base: 'https://api.test',
      store: store,
      httpClient: MockClient((_) async => _json({'error': {'code': 'refresh_reused', 'message': 'x'}}, 401)),
    );
    expect(await api.restoreSession(), isNull);
    expect(store.value, isNull);
  });

  test('a request made while the server is down does not sign the user out', () async {
    final store = MemoryTokenStore()..value = 'R1';
    var expired = false;
    final api = ApiClient(
      base: 'https://api.test',
      store: store,
      httpClient: MockClient((req) async {
        if (req.url.path == '/v1/auth/refresh') throw http.ClientException('no route');
        return _json({'error': {'code': 'unauthorized', 'message': 'no'}}, 401);
      }),
    )..onSessionExpired = () => expired = true;
    await expectLater(api.listConversations(), throwsA(isA<ServerUnreachable>()));
    expect(expired, isFalse);
    expect(store.value, 'R1');
  });

  test('restoreSession without a stored token makes no request', () async {
    var calls = 0;
    final api = ApiClient(
      base: 'https://api.test',
      store: MemoryTokenStore(),
      httpClient: MockClient((_) async {
        calls++;
        return http.Response('', 500);
      }),
    );
    expect(await api.restoreSession(), isNull);
    expect(calls, 0);
  });
}
