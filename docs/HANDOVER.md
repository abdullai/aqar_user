# Subscription handover

The app is Flutter/Dart, with Supabase Edge Functions and PostgreSQL migrations.
Recent work includes `lib/screens/platform_staff_desk_screen.dart` and the
local renewal guard and its test under
`supabase/functions/subscription-renew-cron/`. Inspect Git status and history
before modifying or overwriting them.

Relevant existing paths:

- `lib/services/subscription_service.dart`: subscription reads, offers and promo RPCs.
- `lib/services/subscription_lifecycle_service.dart`: lifecycle and auto-pay RPCs.
- `lib/screens/subscriptions/subscription_plans_screen.dart`: plan actions.
- `lib/screens/subscriptions/payment_checkout_screen.dart`: checkout and promos.
- `lib/services/invoice_service.dart`: invoice output.
- `supabase/functions/subscription-renew-cron/index.ts`: scheduled renewal.
- `supabase/functions/moyasar-webhook/index.ts`: payment notification handling.

The renewal function currently selects active auto-renew subscriptions up to
36 hours before `ends_at`, checks recent pending billing, calculates a charge
and sends a token payment. This is not proof of per-period atomic idempotency,
confirmed consent, correct cancellation races, or successful real payments.
The expiration RPC can expire subscriptions and disable auto-renew at due time;
changing the scheduler cutoff alone can therefore break renewal.

The local migration `20260516150000_subscription_auto_renew_extension_rpc.sql`
defines `subscription_apply_auto_renew_extension`: it locks the billing row,
checks successful status and prevents applying the same billing row twice.
It otherwise treats periods other than `yearly` as monthly and compares the
charge against the plan's current price. The local
`20260911000000_billing_idempotency_and_fulfillment.sql` invokes it for
`auto_renew`. Check the deployed function and discounted-renewal behavior:
the Edge Function's period guard does not independently protect every database
fulfillment path or prevent two different billing rows for one period.

Next: verify actual deployed schema and migration history in a non-production
environment; design and test a transactional renewal claim per subscription
period, cancellation and pending-payment recovery before changing charge timing.
Do not process real payments during development. See `WORK_PROGRESS.md` and
`CHATGPT_TECHNICAL_HANDOVER.md` for evidence, source excerpts and open questions.

## 2026-12-25 | Test payment controls

See WORK_PROGRESS.md and DATABASE_STATUS.md for the local owner panel and deployment prerequisites. Test payments will be unavailable until a verified non-production server supports the new settings and the owner enables them. Recheck billing authorization on the server. The client setting alone cannot enforce gateway policy.

## 2026-12-25 | Navigation and staff verification

Read WORK_PROGRESS.md, DATABASE_STATUS.md and CLOSE_ACTIONS_AR.md before continuing. Validate the two new SQL drafts only on isolated staging. Rebuild web through scripts/build_web_release.ps1 when resources permit. Test login with a pasted code, nested close, back/forward, filters and search after returning from shorts, switching users, and account-specific restored tabs. Check loading and payment lock behavior on small and wide screens. No production changes were made.
