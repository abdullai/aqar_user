import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:aqar_user/core/payment/payment_platform_detector.dart';
import 'package:aqar_user/services/billing_transaction_repository.dart';
import 'package:aqar_user/services/payment_service.dart';
import 'package:aqar_user/services/subscription_admin_report_service.dart';
import 'package:aqar_user/services/subscription_service.dart';

void main() {
  setUpAll(() => dotenv.testLoad(fileInput: ''));

  group('Verified subscription reads', () {
    late SupabaseClient client;
    late SubscriptionService service;
    var failQuery = false;
    var rows = <Map<String, dynamic>>[];
    var requestedUser = '';

    setUp(() async {
      failQuery = false;
      rows = [];
      String encode(Map<String, dynamic> value) =>
          base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
      final token = '${encode({'alg': 'none'})}.'
          '${encode({'sub': 'user-a', 'exp': 4102444800})}.signature';
      client = SupabaseClient(
        'https://test.supabase.co',
        'test-key',
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/token')) {
            return http.Response(
              jsonEncode({
                'access_token': token,
                'refresh_token': 'refresh',
                'expires_in': 3600,
                'token_type': 'bearer',
                'user': {
                  'id': 'user-a',
                  'aud': 'authenticated',
                  'app_metadata': <String, dynamic>{},
                  'user_metadata': <String, dynamic>{},
                  'created_at': '2026-01-01T00:00:00Z',
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }
          requestedUser = request.url.queryParameters['user_id'] ?? '';
          return http.Response(
            failQuery ? '{"message":"unavailable"}' : jsonEncode(rows),
            failQuery ? 500 : 200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      );
      await client.auth.signInWithPassword(
        email: 'test@example.com',
        password: 'test-password',
      );
      service = SubscriptionService(client);
    });

    tearDown(() async => client.dispose());

    test('existing owner keeps access without relisting or renewing the plan', () async {
      final plan = {
        'id': 'old-plan',
        'sort_order': 15,
        'user_type': 'individual',
        'is_active': false,
      };
      final owned = <String, dynamic>{
        'id': 'original',
        'user_id': 'user-a',
        'plan_id': 'old-plan',
        'plan': plan,
        'status': 'active',
        'is_lifetime': true,
        'auto_renew': true,
      };
      rows = [owned];
      final current = await service.getVerifiedCurrentSubscription();
      expect(current?['id'], 'original');
      expect(SubscriptionService.subscriptionRowInPaidAccess(current), isTrue);
      expect(SubscriptionService.subscriptionAutoRenewEnabled(current), isFalse);
      expect(SubscriptionService.filterCatalogPlansForAccountType(
        [plan, {...plan, 'is_active': true}], 'individual',
      ), isEmpty);
      for (final change in <Map<String, dynamic>>[
        {'status': 'expired'}, {'status': 'cancelled'}, {'is_topup': true},
        {'is_trial': true}, {'plan_id': 'other'}, {'is_lifetime': false},
        {'ends_at': '2020-01-01'}, {'starts_at': '2999-01-01'},
        {'cancellation_effective_at': '2020-01-01'},
      ]) {
        final invalid = {...owned, ...change};
        expect(SubscriptionService.subscriptionRowInPaidAccess(invalid), isFalse);
        expect(SubscriptionService.pickPreferredSubscriptionRow([invalid]), isNull);
      }
      rows = [{...owned, 'user_id': 'user-b'}];
      await expectLater(service.getVerifiedCurrentSubscription(), throwsStateError);
    });

    test('distinguishes an empty result from a failed fresh read', () async {
      expect(await service.getVerifiedCurrentSubscription(), isNull);
      expect(requestedUser, 'eq.user-a');
      failQuery = true;
      await expectLater(
        service.getVerifiedCurrentSubscription(),
        throwsA(anything),
      );
    });

    test('filters the photographer audience without falling back to another',
        () async {
      final end = DateTime.now().toUtc().add(const Duration(days: 1)).toIso8601String();
      rows = [
        {
          'id': 'main',
          'status': 'active',
          'ends_at': end,
          'plan': {'user_type': 'individual'},
        },
        {
          'id': 'photo',
          'status': 'active',
          'ends_at': end,
          'plan': {'user_type': 'photographer'},
        },
      ];
      expect(
        (await service.getVerifiedCurrentSubscription(
          planUserType: 'photographer',
        ))?['id'],
        'photo',
      );
      rows.removeLast();
      expect(
        await service.getVerifiedCurrentSubscription(
          planUserType: 'photographer',
        ),
        isNull,
      );
      rows.add({
        'id': 'unknown',
        'status': 'active',
        'ends_at': end,
        'plan': null,
      });
      await expectLater(
        service.getVerifiedCurrentSubscription(planUserType: 'photographer'),
        throwsStateError,
      );
    });
  });

  group('BillingTransactionRepository.normalizedStatus', () {
    test('maps paid aliases to success', () {
      expect(
        BillingTransactionRepository.normalizedStatus({'status': 'paid'}),
        'success',
      );
      expect(
        BillingTransactionRepository.normalizedStatus({'status': 'success'}),
        'success',
      );
    });

    test('maps refund variants', () {
      expect(
        BillingTransactionRepository.normalizedStatus({'status': 'refunded'}),
        'refunded',
      );
      expect(
        BillingTransactionRepository.normalizedStatus(
          {'status': 'partially_refunded'},
        ),
        'partially_refunded',
      );
    });

    test('authorized stays pending until webhook', () {
      expect(
        BillingTransactionRepository.normalizedStatus({'status': 'authorized'}),
        'pending',
      );
    });

    test('expired and cancelled are not success', () {
      expect(
        BillingTransactionRepository.normalizedStatus({'status': 'expired'}),
        'failed',
      );
      expect(
        BillingTransactionRepository.normalizedStatus({'status': 'cancelled'}),
        'failed',
      );
    });
  });

  group('SubscriptionAdminReportService.billingStatusLabel', () {
    test('localizes billing statuses and preserves terminal status meaning',
        () {
      expect(
        SubscriptionAdminReportService.billingStatusLabel(
          {'status': 'completed'},
          isAr: true,
        ),
        'مدفوعة',
      );
      expect(
        SubscriptionAdminReportService.billingStatusLabel(
          {'status': 'expired'},
          isAr: true,
        ),
        'منتهية',
      );
    });
  });

  group('PaymentCapabilityDetector / PaymentPlatformDetector', () {
    test('unsupported wallets stay disabled', () {
      expect(PaymentPlatformDetector.supportsGooglePay(), isFalse);
      expect(
        PaymentPlatformDetector.supportsStcPay(),
        PaymentService.useMoyasarLiveFlow,
      );
      expect(PaymentPlatformDetector.supportsTabby(), isFalse);
      expect(PaymentPlatformDetector.supportsTamara(), isFalse);
      expect(PaymentCapabilityDetector.supportsGooglePay(), isFalse);
    });

    test('STC Pay is wired only when Moyasar is configured', () {
      expect(
        PaymentPlatformDetector.methodToModeKey(SmartPaymentMethod.stcPay),
        'stc_pay',
      );
      expect(PaymentPlatformDetector.supportsStcPay(), isFalse);

      dotenv.testLoad(fileInput: 'MOYASAR_PUBLISHABLE_KEY=pk_test_example');
      expect(PaymentPlatformDetector.supportsStcPay(), isTrue);

      dotenv.testLoad(fileInput: '');
      expect(PaymentPlatformDetector.supportsStcPay(), isFalse);
    });
  });

  group('Subscription access', () {
    test('missing expiry does not grant paid access', () {
      final row = {
        'status': 'active',
        'is_lifetime': true,
        'ends_at': null,
      };

      expect(SubscriptionService.subscriptionRowInPaidAccess(row), isFalse);
      expect(SubscriptionService.pickPreferredSubscriptionRow([row]), isNull);
    });

    test('one-time operation credits are not selected as the main plan', () {
      final main = {
        'id': 'main-subscription',
        'status': 'active',
        'ends_at': DateTime.now()
            .toUtc()
            .add(const Duration(days: 10))
            .toIso8601String(),
        'is_topup': false,
      };
      final credit = {
        'id': 'deal-credit',
        'status': 'active',
        'is_lifetime': true,
        'is_topup': true,
        'ends_at': null,
      };

      expect(
        SubscriptionService.pickPreferredSubscriptionRow([main, credit])?['id'],
        'main-subscription',
      );
      expect(
        SubscriptionService.pickPreferredSubscriptionRow([credit]),
        isNull,
      );
    });
  });
}
