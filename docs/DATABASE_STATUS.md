# Database status

Backend: Supabase PostgreSQL and Edge Functions. Relevant existing tables include
`subscription_plans`, `user_subscriptions`, `billing_transactions` and
`saved_cards`; actual deployed definitions still require verification.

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
