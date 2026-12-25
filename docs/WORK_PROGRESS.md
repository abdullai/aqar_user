# Subscription work progress

Last updated: 2026-12-25.

## Completed locally

- `lib/services/subscription_service.dart` and
  `lib/screens/subscriptions/subscription_plans_screen.dart`: earlier changes
  verify the current subscription and refresh the plan screen; this does not
  establish that all subscription requirements are complete.
- `supabase/functions/subscription-renew-cron/index.ts` uses
  `renewal_period.ts` to skip one-time, lifetime, missing and unknown periods.
  `renewal_period_test.ts` has three passing focused Node tests: monthly/yearly,
  one-time/lifetime, and missing/unknown periods.
- `lib/screens/platform_staff_desk_screen.dart` retained the existing
  formatting-only changes alongside its restored functionality.

## Not complete

- Renewal due-date handling, cancellation races, per-period idempotency,
  retries, pending payments and integration tests. The local database
  extension function also needs an independently verified period guard.
- Entitlement carryover and FIFO, complete upgrade settlement, all requested
  plan types, centralized promotions, administration and accounting.
- Tax configuration, legal invoice requirements and real gateway verification.
- Database migration reconciliation, full analysis, build and deployment.

## Current stop

The local renewal change is not deployed. Available memory was about 196 MB
when this handover was written. No active agent-owned background shell was
identified. Resume with a verified test database and enough free memory;
read `HANDOVER.md`, `SUBSCRIPTION_RULES.md` and `DATABASE_STATUS.md`.

The subsequent targeted review produced `CHATGPT_TECHNICAL_HANDOVER.md`,
including the local renewal, fulfillment, upgrade and tax evidence. It did
not modify financial code, run tests, access the database or deploy.

On 2026-12-25, `.vscode/settings.json` was updated to exclude generated
directories from workspace file watching and add Gradle and coverage search
exclusions. A lightweight Node JSON check passed and confirmed the selected
source paths were not excluded. No payment, tax or database code was changed.
Available memory was approximately 233 MB after that check; heavy tests and
builds remain deferred.
