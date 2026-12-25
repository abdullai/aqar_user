# Local development checkpoint, 2026-12-25

Available memory fell to 195 MiB. Heavy checks stopped under AGENTS.md.
No database changes, deployment, live charges or external requests were made.

- Tax saves normalize local RPC snapshots and omit blank date fields. Omission
  preserves existing dates. Explicit date removal still needs a server contract.
  The real estate tab uses returned settings. Flutter tests added, not run.
- Reviewed OTP paths now require debug and PROD=false for development codes.
  Device notification queries require a user. Verify internal device delivery,
  production server-side suppression, challenge binding and notification RLS.
  Payment sandbox configuration remains unchanged.
- Renewal now requires the selected card, a matching canonical quote and a
  current subscription before claiming. Node helper tests passed 4/4.
  The handler parsed after TypeScript stripping. No Deno integration run.
  Claim and billing insertion remain separate. Test cancellation races,
  recovery, expiry scheduling, VAT and gateway reconciliation before rollout.
- Pending Flutter analysis, tests, database history reconciliation in verified
  non-production, staff permissions, tax approvals, and wider feature review.

## Follow-up review

- Removed unreachable fallback returns after both tax save try/catch blocks.
  The shared parser still returns bad_response for invalid settings.
- Renewal end dates now clamp to the last UTC day of the target month.
  Immediate paid responses require matching account, billing reference,
  purpose, amount, currency and gateway mode before recording success.
  Failed outcome RPCs stop fulfillment. Reconcile unresolved payments before
  retrying. Test gateway response fields in sandbox before deploying.
- Six Node helper tests passed. Handler syntax parsed after type stripping.
  Git whitespace check passed. Memory remained below 500 MiB (374 MiB at
  verification). Dart analysis, Flutter and full integration tests deferred.

## Resource and acceptance review

Windows reported 2924 MiB total and 352 MiB free at the Flutter check.
VS Code stayed open. No application was terminated or disk cache deleted.
Additional generated folders are excluded from editor file watching.
Cover and thumbnail decode widths now depend on display size and density.
Verify image fidelity and memory on a device, including switching between
video and images after refreshing a listing. No measured savings yet.

Run `node scripts/verify_development.cjs` for the light checks. All 32 sections
and 519 entries in [the checklist](PROJECT_ACCEPTANCE_AR.md) were counted,
editor settings parsed and six renewal tests passed. Node warned about
module type detection. With `--flutter`, the tool deferred analysis and
tests below 500 MiB. Resume with that flag once sufficient RAM is available.
The check runs before each Flutter command, not continuously during it.

## Retired plan and renewal checks

The user removed the indefinite main plan from scope. Catalog rank 15 is
excluded from Flutter selection, checkout, upgrades and renewal eligibility.
An open-ended row alone does not grant paid access. Commit 33f9203 preserves
the existing owner's active, matching individual rank 15 entitlement.
Do not erase historical invoices or confuse the shared SQL program code
with operation credits at ranks 16, 23 and 24. The checkout period for those
credits is one_time. Verify credit purchase, quota consumption and display
for each eligible account type on a development database.

The historical 20261023020000 migration activates rank 15. The separate
supabase/sql/retire_main_plan_15_dry_run.sql is an unexecuted draft ending
in ROLLBACK. It is not a deployed migration. Reconcile database history,
inspect existing subscriptions, verify joins and test against fixtures before
changing any database. Review preexisting pending payments and any server
entitlement RPCs separately. Nothing was deployed or charged.

Light checks passed with 6 helper and 3 simulated handler tests. The latter
exercise filtered selection, cancellation, card changes and duplicate claims
with no remote clients. The runner deferred Flutter at 271 MiB free. Dart
catalog and access tests were updated but remain unexecuted. Checklist
sections 7, 11 and 29 remain open pending integration evidence.
