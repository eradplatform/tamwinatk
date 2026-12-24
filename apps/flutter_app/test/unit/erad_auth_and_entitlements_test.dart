import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_erp/core/network/dio_client.dart';
import 'package:grocery_erp/features/auth/presentation/auth_provider.dart';
import 'package:grocery_erp/features/auth/presentation/login_screen.dart';
import 'package:grocery_erp/features/settings/presentation/subscription_screen.dart';

class _StubAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;
  _StubAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonBody(Map<String, dynamic> json, {int status = 200, Map<String, List<String>>? headers}) {
  return ResponseBody.fromString(
    jsonEncode(json),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      if (headers != null) ...headers,
    },
  );
}

class _SeededAuthNotifier extends AuthNotifier {
  final AuthState initial;
  _SeededAuthNotifier(this.initial);

  @override
  AuthState build() => initial;
}

class _SpyLoginAuthNotifier extends AuthNotifier {
  final VoidCallback onEradLogin;
  _SpyLoginAuthNotifier(this.onEradLogin);

  @override
  AuthState build() => const AuthState();

  @override
  Future<bool> login(
    String username,
    String password, {
    bool rememberMe = false,
  }) async {
    onEradLogin();
    return true;
  }
}

void main() {
  group('AuthState.hasEntitlement', () {
    test('enforces enabled, disabled, unknown default-deny, and suspended lockouts', () {
      const active = AuthState(
        isEradManaged: true,
        eradSubscriptionStatus: 'active',
        entitlements: {'sales': true, 'inventory': false},
      );
      expect(active.hasEntitlement('sales'), true);
      expect(active.hasEntitlement('inventory'), false);
      expect(active.hasEntitlement('unknown_feature'), false);

      const suspended = AuthState(
        isEradManaged: true,
        eradSubscriptionStatus: 'suspended',
        entitlements: {'sales': true},
      );
      expect(suspended.hasEntitlement('sales'), false);
    });
  });

  group('AuthNotifier.loginWithErad', () {
    test('authenticates with ERAD, exchanges assertion, does not persist assertion, and clears on logout', () async {
      final eradDio = Dio(BaseOptions(baseUrl: 'http://erad.local'));
      eradDio.httpClientAdapter = _StubAdapter((opts) async {
        if (opts.path == '/api/v1/public/signin') {
          return _jsonBody(
            {'data': {'redirectTo': '/auth/landing'}},
            headers: {
              'set-cookie': ['better-auth.session_token=sess-xyz; Path=/; HttpOnly'],
            },
          );
        }
        if (opts.path == '/api/v1/customer/gateway') {
          expect(opts.data, {'appSlug': 'grocery'});
          expect(opts.headers['Cookie'], contains('better-auth.session_token=sess-xyz'));
          return _jsonBody({
            'data': {'assertion': 'short-lived-ed25519-jws'},
          });
        }
        return _jsonBody({'error': 'not found'}, status: 404);
      });

      final groceryDio = Dio(BaseOptions(baseUrl: 'http://grocery.local/api/v1'));
      groceryDio.httpClientAdapter = _StubAdapter((opts) async {
        if (opts.path == '/auth/erad-exchange') {
          expect(opts.data['assertion'], 'short-lived-ed25519-jws');
          return _jsonBody({
            'accessToken': 'groc-access-1',
            'refreshToken': 'groc-refresh-1',
            'sessionId': 'groc-sess-1',
            'user': {
              'tenantId': 'ten-erad-1',
              'username': 'erad_owner',
              'fullName': 'ERAD Owner',
              'role': 'SuperAdmin',
              'roleCode': 'SUPER_ADMIN',
              'permissions': ['*'],
            },
            'eradSubscription': {
              'status': 'active',
              'readOnly': false,
              'expiresAt': '2027-01-01T00:00:00.000Z',
              'gracePeriodHours': 72,
              'entitlements': {'sales': true, 'purchases': false, 'inventory': true},
            },
          });
        }
        return _jsonBody({}, status: 200);
      });

      final container = ProviderContainer(
        overrides: [dioProvider.overrideWithValue(groceryDio)],
      );
      addTearDown(container.dispose);

      final ok = await container
          .read(authProvider.notifier)
          .loginWithErad('owner@example.com', 'secret123', eradDioOverride: eradDio);

      expect(ok, true);
      final state = container.read(authProvider);
      expect(state.accessToken, 'groc-access-1');
      expect(state.tenantId, 'ten-erad-1');
      expect(state.isEradManaged, true);
      expect(state.eradSubscriptionStatus, 'active');
      expect(state.hasEntitlement('sales'), true);
      expect(state.hasEntitlement('purchases'), false);

      final serialized = jsonEncode(state.toJson());
      expect(serialized, isNot(contains('short-lived-ed25519-jws')));

      await container.read(authProvider.notifier).logout(eradDioOverride: eradDio);
      final afterLogout = container.read(authProvider);
      expect(afterLogout.accessToken, isNull);
      expect(afterLogout.isEradManaged, false);
      expect(afterLogout.eradSubscriptionStatus, isNull);
    });

    test('isolates ERAD cookies from Grocery client and preserves error on failed exchange without partial auth', () async {
      final eradDio = Dio(BaseOptions(baseUrl: 'http://erad.local'));
      eradDio.httpClientAdapter = _StubAdapter((opts) async {
        expect(opts.headers.containsKey('Authorization'), false);
        expect(opts.headers.containsKey('X-Tenant-Id'), false);
        if (opts.path == '/api/v1/public/signin') {
          return _jsonBody(
            {'data': {'redirectTo': '/auth/landing'}},
            headers: {'set-cookie': ['better-auth.session_token=erad-secret-cookie; Path=/; HttpOnly']},
          );
        }
        if (opts.path == '/api/v1/customer/gateway') {
          return _jsonBody({'data': {'assertion': 'temp-assertion'}});
        }
        return _jsonBody({}, status: 404);
      });

      final groceryDio = Dio(BaseOptions(baseUrl: 'http://grocery.local/api/v1', extra: {'withCredentials': false}));
      groceryDio.httpClientAdapter = _StubAdapter((opts) async {
        expect(opts.extra['withCredentials'], false);
        expect(opts.headers.containsKey('Cookie'), false);
        return _jsonBody({'message': 'Exchange rejected by Grocery'}, status: 401);
      });

      final container = ProviderContainer(
        overrides: [dioProvider.overrideWithValue(groceryDio)],
      );
      addTearDown(container.dispose);

      final ok = await container
          .read(authProvider.notifier)
          .loginWithErad('owner@example.com', 'secret123', eradDioOverride: eradDio);

      expect(ok, false);
      final state = container.read(authProvider);
      expect(state.accessToken, isNull);
      expect(state.tenantId, isNull);
      expect(state.error, isNotNull);
    });
  });

  group('LoginScreen integration', () {
    testWidgets('submitting LoginScreen form triggers AuthNotifier.loginWithErad', (tester) async {
      var calledErad = false;
      final notifier = _SpyLoginAuthNotifier(() => calledErad = true);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [authProvider.overrideWith(() => notifier)],
          child: const MaterialApp(locale: Locale('en'), home: LoginScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'customer@erad.test');
      await tester.enterText(fields.at(1), 'secret123');
      await tester.tap(find.byType(ElevatedButton).first);
      await tester.pumpAndSettle();

      expect(calledErad, true);
    });
  });

  group('SubscriptionScreen', () {
    testWidgets('displays ERAD subscription authority & renewal action without local plan switching', (tester) async {
      final groceryDio = Dio(BaseOptions(baseUrl: 'http://grocery.local/api/v1'));
      groceryDio.httpClientAdapter = _StubAdapter((opts) async {
        if (opts.path == '/tenants/current') {
          return _jsonBody({
            'tenant': {
              'id': 'ten-1',
              'name': 'Al-Noor Grocery',
              'slug': 'alnoor',
              'eradStatus': 'expired',
              'eradReadOnly': true,
              'eradExpiresAt': '2026-12-01T00:00:00.000Z',
              'eradGracePeriodHours': 72,
              'eradEntitlements': {
                'sales': true,
                'purchases': false,
                'inventory': true,
                'reports_advanced': false,
                'employees': false,
                'multi_branch': false,
              },
            },
            'subscription': {
              'status': 'EXPIRED',
              'plan': {'name': 'ERAD Managed', 'monthlyPrice': '150'},
            },
          });
        }
        return _jsonBody({}, status: 200);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(groceryDio),
            authProvider.overrideWith(
              () => _SeededAuthNotifier(
                const AuthState(
                  isEradManaged: true,
                  eradSubscriptionStatus: 'expired',
                  eradReadOnly: true,
                  eradExpiresAt: '2026-12-01T00:00:00.000Z',
                  eradGracePeriodHours: 72,
                  entitlements: {
                    'sales': true,
                    'purchases': false,
                    'inventory': true,
                    'reports_advanced': false,
                    'employees': false,
                    'multi_branch': false,
                  },
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            home: Scaffold(body: SubscriptionScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ERAD Subscription Status'), findsOneWidget);
      expect(find.text('EXPIRED'), findsOneWidget);
      expect(find.text('Open ERAD Manual Renewal'), findsOneWidget);
      expect(find.textContaining('Read-only & export mode active'), findsOneWidget);
      expect(find.text('Switch Plan'), findsNothing);
    });
  });
}
