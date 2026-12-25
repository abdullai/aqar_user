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
