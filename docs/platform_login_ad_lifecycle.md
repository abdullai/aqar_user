# Platform login ad lifecycle: current limits

Apply `20261223040000_platform_login_ad_owner.sql` only after
`20261223030000_platform_ad_review.sql`. No migration is deployed by this
repository change.

Active owners' login-ad saves submit and approve in one transaction. A pending
change to the same ad is rejected as superseded, with an audit reason; a
failure rolls that rejection back. Other authorized ad staff still submit
snapshots for an authorized administrator's manual decision. Other placements
retain the existing review workflow.

**Not implemented:** automatic approval after 24 hours, a scheduled executor,
ad deletion/deactivation requests, schedule editing, or scheduled visibility.
No cron job is installed or claimed. Do not configure a cron job against the
existing review RPC: it requires an authenticated staff identity and does not
provide a system-actor audit trail. A future executor must be separately
implemented with restricted execution permissions, transactional locking,
failure reporting and explicit system-actor/reason auditing, and tested before
an operator configures and monitors it.

The nullable `public.ads.platform_starts_at` and `platform_ends_at` columns are
reserved for feed integration and stored as `timestamptz`; the end must be
later than the start when both are present. They are **not enforced by the
current publishing workflow**. Keep them null until the feed and review
workflow support them. Future input must identify times as Asia/Riyadh, convert
them to instants, and enforce start inclusive/end exclusive at read time.

Before using this change, test in a disposable database with the deployed
schema and actual client roles:

1. As an active owner, save a login ad and confirm its review, live ad and
   owner/time/reason audit entries commit together. Change an ad with a pending
   request and verify that request is rejected and audited.
2. Repeat with invalid media or titles and confirm the old ad and any pending
   request remain unchanged. As non-owner ad staff, confirm the save stays
   pending until an administrator approves, and rejection never publishes.
3. Race an owner save against review and another save for the same ad; check
   there is at most one successful pending decision and no partial publication.
   Test direct client writes and execution of internal functions as `anon`,
   `authenticated`, unrelated users and ad staff. Confirm unauthorized access
   fails and user property/request flows remain unchanged.
4. Confirm both schedule columns are nullable, reject an end at or before a
   start, and do not assume they affect visibility. Verify database audit rows,
   not just the UI. Investigate any unexpected privileges or failures before
   production use.

These are deployment verification instructions, not a claim that the tests were
run against the target database. Once a future scheduler exists, separately
verify `pg_cron` availability and privileges, install only its documented
least-privilege job, inspect its run/failure history, and test concurrent runs
and downtime recovery in a staging environment.
