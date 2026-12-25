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
