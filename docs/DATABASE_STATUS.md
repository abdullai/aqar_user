# Database status

Backend: Supabase PostgreSQL and Edge Functions. Relevant existing tables include
`subscription_plans`, `user_subscriptions`, `billing_transactions` and
`saved_cards`; actual deployed definitions still require verification.

## 2027-01-02 | Market-offer gate and billing reconciliation

The user supplied a successful manual execution result for
`20270101231000_scope_deal_subscription_to_market_requests.sql`, and a
read-only function query confirms the remote offer-submission function matches
that migration. Its request-offer path does not check
`deal_completion_subscription_required()`, and one-time credit consumption
uses the caller UID while main-plan allowance is billed to the organization
owner. Migration history still does not record version `20270101231000`.

Local draft `20270102010000_restore_market_offer_gate_and_billing.sql` restores
the request gate and aligns usage-event counts to the billing owner. It has
not been executed or tested against PostgreSQL. Do not push it or repair
migration history until the full remote effects are reconciled and the draft
passes rollback-only tests on a restorable, isolated non-production database.
The latest `supabase db push --linked --dry-run` listed both 202701 migrations
as pending; it made no remote changes. The user identifies the linked target
as a development database, although project metadata has no environment label.
The focused Flutter allowance test passed all three cases after a guarded
preflight measured 527 MiB available. Free physical memory measured 857 MiB
after the test and completed PowerShell sessions were stopped. Edge and Xbox
Game Bar background processes were closed. No SQL or migration ran; both
202701 migrations still require schema reconciliation and rollback-only
validation on a restorable isolated non-production database.

The local corrective draft was further adjusted to require offerer quota even
when the requester purchased instant priority. It is still untested in
PostgreSQL. A later guarded analyzer preflight measured 390 MiB, so analysis
did not start; editor diagnostics were clear. No database writes or history
repair occurred. Pushing `main` would deploy the web app to Firebase's `live`
channel, so production publication is blocked pending verification.

There are 252 local SQL migration files. A prior dry run listed 10 as not
recorded remotely, but prior observations indicated that some changes may
already exist. Database authentication failed during previous inspection, and
Docker was unavailable for a dump. The current schema, environment and applied
history have not been independently reconciled; do not assume the dry-run
list accurately describes missing changes.

Do not delete or rewrite historical migrations, repair migration history, or
run a blanket push without inspecting the target and its schema. Test new
changes against a verified development database and a restorable backup.
Production migrations and deployment require verified results and separate
approval. No new database migration was created for the local renewal guard.

## 2026-12-25 | Unapplied development payment settings

Local draft 20261225070000_development_payment_settings.sql introduces a singleton, authenticated read RPC and active owner write RPC with revision and audit. Enabling requires a private development_payments_allowed opt-in in auth_runtime_config. Missing opt-in disables both settings. Neither the migration nor supabase/tests/development_payment_settings.sql was executed. Verify grants, helper dependencies, audit, Realtime publication and rollback in isolated development first. No remote state inferred.

## 2026-12-25 | Staff controls awaiting staging

The new local migrations 20261225080000_owner_staff_permissions.sql and 20261225090000_staff_subscription_review.sql are unapplied. Review schema compatibility, current RPC overloads and client grants, then exercise supabase/tests/owner_staff_permissions.sql and supabase/tests/staff_subscription_review.sql on an isolated seeded test database with outbound notifications disabled. Verify owner protection, independent approval, ticket expiry, overlapping grants, refund and renewal races, unchanged terms, audit and exactly one notice. No claims about remote grants or execution.
