import 'package:flutter_test/flutter_test.dart';
import 'package:aqar_user/core/payment/checkout_journey.dart';
import 'package:aqar_user/core/subscription/plan_display_copy.dart';
import 'package:aqar_user/services/subscription_service.dart';
import 'package:aqar_user/widgets/subscription/subscription_ui_helpers.dart';

void main() {
  test('photographer paid catalog includes live plans 31 through 33 only', () {
    final rows = [
      {'user_type': 'photographer', 'sort_order': 0, 'is_trial_plan': true},
      {'user_type': 'photographer', 'sort_order': 31, 'is_trial_plan': false},
      {'user_type': 'photographer', 'sort_order': 32, 'is_trial_plan': false},
      {'user_type': 'photographer', 'sort_order': 33, 'is_trial_plan': false},
      {'user_type': 'marketer', 'sort_order': 1, 'is_trial_plan': false},
    ];

    expect(
      SubscriptionService.allowedSortOrdersForAccountType('photographer'),
      [31, 32, 33],
    );
    expect(
      SubscriptionService.filterCatalogPlansForAccountType(
        rows,
        'photographer',
      ).map((plan) => plan['sort_order']),
      [31, 32, 33],
    );
  });

  test('individual users can see their plans and deal top-ups only', () {
    final rows = [
      {'user_type': 'individual', 'sort_order': 1, 'is_trial_plan': false},
      {'user_type': 'individual', 'sort_order': 14, 'is_trial_plan': false},
      {'user_type': 'individual', 'sort_order': 15, 'is_trial_plan': false},
      {'user_type': 'individual', 'sort_order': 11, 'is_trial_plan': false},
      {'user_type': 'individual', 'sort_order': 13, 'is_trial_plan': false},
      {'user_type': 'individual', 'sort_order': 16, 'is_trial_plan': false},
      {'user_type': 'individual', 'sort_order': 12, 'is_trial_plan': false},
      {'user_type': 'individual', 'sort_order': 23, 'is_trial_plan': false},
      {'user_type': 'marketer', 'sort_order': 1, 'is_trial_plan': false},
      {'user_type': 'individual', 'sort_order': 0, 'is_trial_plan': true},
    ];

    expect(
      SubscriptionService.allowedSortOrdersForAccountType('owner_individual'),
      [1, 14, 11, 12, 16, 23],
    );
    expect(
      SubscriptionService.filterCatalogPlansForAccountType(
        rows,
        'owner_individual',
      ).map((plan) => plan['sort_order']),
      [1, 11, 12, 14, 16, 23],
    );
    expect(
      SubscriptionService.allowedSortOrdersForAccountType('owner_individual'),
      isNot(contains(13)),
    );
  });

  test('retired main plan is hidden beside recurring plans',
      () {
    final rows = [
      {
        'id': 'partner-monthly',
        'user_type': 'individual',
        'sort_order': 1,
        'plan_program': 'monthly',
      },
      {
        'id': 'retired',
        'user_type': 'individual',
        'sort_order': 15,
        'plan_program': 'lifetime_one_time',
      },
    ];

    final visible = SubscriptionService.filterCatalogPlansForAccountType(
      rows,
      'user',
    );

    expect(visible.map((plan) => plan['id']), [
      'partner-monthly',
    ]);
  });

  test('legacy credits stay selectable without enabling a retired main plan', () {
    for (final rank in [16, 23, 24]) {
      for (final program in ['one_time', 'lifetime_one_time']) {
        final credit = {'sort_order': rank, 'plan_program': program};
        expect(SubscriptionService.isOperationCredit(credit), isTrue);
        expect(SubscriptionService.isRetiredPlan(credit), isFalse);
      }
    }
    expect(SubscriptionService.isRetiredPlan({'sort_order': '15'}), isTrue);
    expect(SubscriptionService.isRetiredPlan({
      'sort_order': 1,
      'plan_program': 'lifetime_one_time',
    }), isTrue);
  });

  test('catalog deduplication preserves different programs at the same rank',
      () {
    final rows = [
      {
        'id': 'monthly',
        'user_type': 'individual',
        'sort_order': 1,
        'plan_program': 'monthly',
      },
      {
        'id': 'yearly',
        'user_type': 'individual',
        'sort_order': 1,
        'plan_program': 'yearly',
      },
    ];

    final visible = SubscriptionService.filterCatalogPlansForAccountType(
      rows,
      'user',
    );

    expect(visible.map((plan) => plan['id']), ['monthly', 'yearly']);
  });

  test('subscription plans always start on monthly billing', () {
    expect(SubscriptionUiHelpers.initialPlanPeriod(), 'monthly');
  });

  test('purchase actions wait for verified state of the signed-in user', () {
    bool ready({
      required String? userId,
      required String? resolvedUserId,
      bool failed = false,
      bool requiresBillingContext = true,
      bool billingContextReady = true,
    }) {
      return SubscriptionUiHelpers.canShowPurchaseActions(
        userId: userId,
        resolvedUserId: resolvedUserId,
        subscriptionLoadFailed: failed,
        requiresBillingContext: requiresBillingContext,
        billingContextReady: billingContextReady,
      );
    }

    expect(ready(userId: 'user-a', resolvedUserId: null), isFalse);
    expect(ready(userId: 'user-b', resolvedUserId: 'user-a'), isFalse);
    expect(
      ready(
        userId: 'user-a',
        resolvedUserId: 'user-a',
        failed: true,
      ),
      isFalse,
    );
    expect(
      ready(
        userId: 'user-a',
        resolvedUserId: 'user-a',
        billingContextReady: false,
      ),
      isFalse,
    );
    expect(
      ready(
        userId: 'user-a',
        resolvedUserId: 'user-a',
        requiresBillingContext: false,
      ),
      isTrue,
    );
    expect(ready(userId: 'user-a', resolvedUserId: 'user-a'), isTrue);
  });

  test('plan price policy uses configured discounts and limits', () {
    final plan = {
      'sort_order': 1,
      'price_monthly': 100,
      'price_yearly': 1140,
      'auto_pay_discount_percent': 5,
    };

    final policy = PlanDisplayCopy.policyLine(plan, lang: 'en');

    expect(policy, contains('5% monthly discount'));
    expect(policy, contains('5% below 12 monthly payments'));
    expect(policy, isNot(contains('20%')));
    expect(policy, isNot(contains('no extra seats')));
  });

  test('yearly subscribers can only upgrade to a yearly plan', () {
    final current = {
      'id': 'subscription-1',
      'plan_id': 'plan-1',
      'status': 'active',
      'period': 'yearly',
      'plan': {'sort_order': 1},
    };
    final higherTier = {'id': 'plan-2', 'sort_order': 4};

    bool canUpgrade(String targetPeriod) =>
        SubscriptionUiHelpers.showUpgradePlanButton(
          currentRow: current,
          targetPlan: higherTier,
          targetPeriod: targetPeriod,
          inPaidPeriod: (_) => true,
          planSortOrder: (plan) => plan['sort_order'] as int,
        );

    expect(canUpgrade('monthly'), isFalse);
    expect(canUpgrade('yearly'), isTrue);
  });

  test('one-time individual deal and request credits are standalone actions',
      () {
    final dealCredit = {
      'user_type': 'individual',
      'sort_order': 16,
      'plan_program': 'lifetime_one_time',
      'max_market_offers': 1,
      'max_listing_requests': 0,
    };
    final requestCredit = {
      'user_type': 'individual',
      'sort_order': 23,
      'plan_program': 'lifetime_one_time',
      'max_market_offers': 0,
      'max_listing_requests': 1,
    };

    expect(
      PlanDisplayCopy.aboutParagraph(
        dealCredit,
        lang: 'ar',
        planName: 'إضافة صفقة',
      ),
      contains('رصيد لإتمام صفقة واحدة'),
    );
    expect(
      PlanDisplayCopy.aboutParagraph(
        requestCredit,
        lang: 'ar',
        planName: 'طلب واحد',
      ),
      contains('طلب عقاري واحد'),
    );
    expect(
      PlanDisplayCopy.aboutParagraph(
        {
          'user_type': 'marketer',
          'sort_order': 23,
          'plan_program': 'lifetime_one_time',
          'max_listing_requests': 10,
        },
        lang: 'en',
        planName: 'Listing Requests',
      ),
      isNot(contains('One property-request credit')),
    );
    expect(CheckoutJourney.isAddOnPlan(dealCredit), isTrue);
    expect(CheckoutJourney.isAddOnPlan(requestCredit), isTrue);
    expect(
      CheckoutJourney.resolve(plan: dealCredit),
      SubscriptionCheckoutKind.oneTimeOperationCredit,
    );
    expect(
      CheckoutJourney.resolve(plan: requestCredit),
      SubscriptionCheckoutKind.oneTimeOperationCredit,
    );
  });

  test(
      'marketing operation credits are standalone without reusing legacy sort 23',
      () {
    final marketingDeal = {
      'user_type': 'marketer',
      'sort_order': 16,
      'plan_program': 'lifetime_one_time',
      'max_market_offers': 1,
    };
    final marketingRequest = {
      'user_type': 'marketer',
      'sort_order': 24,
      'plan_program': 'lifetime_one_time',
      'max_listing_requests': 1,
    };
    final legacyMarketingRequest = {
      'user_type': 'marketer',
      'sort_order': 23,
      'plan_program': 'lifetime_one_time',
      'max_listing_requests': 10,
    };
    final recurringDealTopup = {
      'user_type': 'marketer',
      'sort_order': 11,
      'plan_program': 'monthly',
      'max_market_offers': 10,
    };

    expect(
      SubscriptionService.allowedSortOrdersForAccountType('marketer'),
      [1, 4, 11, 12, 16, 21, 22, 24],
    );
    expect(
      SubscriptionService.allowedSortOrdersForAccountType('office'),
      [2, 4, 11, 12, 16, 21, 22, 24],
    );
    expect(
      SubscriptionService.allowedSortOrdersForAccountType('company'),
      [3, 4, 11, 12, 16, 24],
    );
    expect(CheckoutJourney.isStandaloneOperationCredit(marketingDeal), isTrue);
    expect(
      CheckoutJourney.isStandaloneOperationCredit(marketingRequest),
      isTrue,
    );
    expect(
      PlanDisplayCopy.aboutParagraph(
        marketingRequest,
        lang: 'en',
        planName: 'One Property Request Credit',
      ),
      contains('One property-request credit'),
    );
    expect(
      PlanDisplayCopy.marketOffersLine(marketingDeal, lang: 'en'),
      contains('Complete one deal'),
    );
    expect(
      PlanDisplayCopy.listingRequestsLine(marketingRequest, lang: 'en'),
      contains('Publish one property request'),
    );
    expect(
      CheckoutJourney.isStandaloneOperationCredit(legacyMarketingRequest),
      isFalse,
    );
    expect(
      CheckoutJourney.isStandaloneOperationCredit(recurringDealTopup),
      isFalse,
    );
  });
}
