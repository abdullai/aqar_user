# Subscription work progress

Last updated: 2026-12-25.

## Editor diagnostics and tax input follow-up

- Commit ef1a469 fixed five multi-line if statements and three relative
  lib imports. The lightweight source checks detected all eight occurrences
  before the fix and none afterward. Scanned 811 Dart files for those two
  patterns. This does not substitute for Flutter analysis or IDE diagnostics.
- VAT number validation now allows an empty number only when VAT is disabled.
  Both forms validate calendar dates and pairs of effective timestamps before
  invoking the save RPC. Empty dates preserve server values. Cross-checking
  omitted bounds against stored dates still needs server-side validation.
- Passed 57 tax checks, 20 subscription access checks and 9 Node tests.
  Node module detection and experimental API warnings remain. Available
  memory was 392 MiB. Full Flutter analysis and integration tests deferred.

## Keyboard and tax forms, local verification

- Hardware scroll handlers now skip ordinary typing, shortcuts and text
  editing before looking for a vertical scroll target. Review attached
  keyboards on mobile, directional navigation, overlays and reversed lists.
- Both tax forms use AqarTextField, expandable dropdowns, localized errors
  and retry on invalid settings reads. Updates to a single classification
  no longer reload the entire form. Verify failed writes and unsaved edits
  in a development database. No database or gateway changes were executed.
- Tax input accepts Arabic, Persian and Latin digits with a decimal point,
  decimal comma or Arabic decimal separator. Percentages exceeding two
  decimal places are rejected instead of silently rounded.
- The verification script now runs standalone Dart suites sequentially when
  it locates dartvm on PATH. Passed 20 access and 41 tax checks plus 9 Node
  tests. Node reported module detection and experimental type stripping.
  The Flutter gate deferred at 370 MiB. Flutter analysis and widget tests,
  including the added 320, 768 and 1440 logical pixel cases in both directions,
  are pending. Browser, native device and store builds are unverified.
  No direct access to the editor Problems panel.

## Existing owner exception, local commit 33f9203

Keep the original active individual subscription for retired rank 15. Catalog
and checkout eligibility are separate from entitlement. Cached plans are
filtered and stale detail or checkout routes dismiss without an unavailable
card. Access depends on a matching joined plan and subscription, not a
hard-coded user ID. Verify the actual owner's record, inactive-plan RLS and
account switching before deployment. The user reports one owner. The draft
SQL checks that assumption and snapshots entitlements in a rollback-only run.
No SQL was executed. Keep the earlier tax notes below for their history.

Local evidence recorded on 2026-12-25:

- Dart VM ran tool/check_subscription_access.dart (20 checks passed) and
  tool/check_tax_settings.dart (19 checks passed), one at a time.
- node scripts/verify_development.cjs passed the six helper and three
  simulated renewal tests. No actual gateway, database or deployment.
- A targeted Flutter run started with 514 MiB available and was stopped at
  445 MiB. Flutter tests and analysis remain unverified. Resume with the
  billing, photographer catalog and tax settings tests before full checks.

## Tax administration: current checkpoint

- The user reports successfully executing the SQL equivalent to
  `20261225060000_real_estate_tax_platform_settings.sql`. This is a user
  report, not independent verification of the database, environment, or
  migration-history record. The applied status of the other local migrations,
  including `20261225050000_vat_foundation_and_renewal_claim.sql`, is unknown.
  Do not rerun or push migrations without reconciling the target schema and
  history, and test changes in a verified non-production database first.
- The two local tax administration tabs are not evidence of the requested
  approval workflow. The reported real-estate SQL allows active platform
  staff with `is_owner`, `can_grant`, or `can_finance` to update settings
  directly, without owner approval. The local VAT migration has a similar
  direct-write authorization pattern. Dedicated permissions, approval,
  notifications, monitoring, reporting, printing, and export have not been
  established end-to-end.
- Both settings upsert RPCs in the local migrations return settings on
  success, whereas their widgets check `result['ok'] == true`. Blank date
  strings sent from the widgets may also fail SQL date/timestamp casts.
  Fix and test the contracts alongside the authorization workflow; do not
  assume an apparent save failure means the database was not changed.
- Instant propagation, correct calculation across all clients and historical
  invoices, VAT concealment when disabled, and ZATCA compliance are not
  verified. The current QR implementation is not proof of phase-two
  compliance. Do not treat either tax system as production-ready.
- Available physical memory was approximately 216 MiB at this checkpoint,
  below the 500 MB threshold. Heavy processes, database integration tests,
  and release builds were deferred. No database or financial code was changed
  in this checkpoint.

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

## 2026-12-25 | Development OTP and saved cards

- Bound OTP notice parsing to the user and challenge, removed automatic copying
  and legacy login code storage, and guarded delayed verification responses.
  Failed login resends release the timer. Device verification uses serial retries.
- Removed automatic mock card deletion on reads. Payment screens invalidate on
  account change, ignore stale loads and select eligible cards only.
- Local light checks passed on 816 Dart files for the two reported patterns,
  plus 20 access, 57 tax, 10 OTP, 7 card, 6 renewal and 3 preflight cases.
  Dart formatter parsed edited sources. No database writes, payment or deployment.
- Available RAM fell to 172 MiB. Defer heavy work under 500 MiB. Next run full
  analysis and Flutter tests one at a time when resources permit. On verified
  staging exercise OTP delivery, resend failures, device removal, fast PIN,
  account changes mid-checkout, sandbox cards, offline recovery and responsive
  keyboard layouts. Remaining acceptance items require independent verification.

## 2026-12-25 | Development payments and offer eligibility

- Standing reference verified against the resubmitted brief. Track 32 sections and 519 acceptance entries in PROJECT_ACCEPTANCE_AR.md with later user overrides.
- Implemented locally, integration pending. Billing tab owner controls, bilingual labels, revision checks, account invalidation, Realtime updates, reconnect, resume and timed refresh. Test mode defaults off without an authenticated successful read. Disabled test cards are hidden, never purged.
- Promotion picker discards expired options on a timer and again on selection. Requires server eligibility and a fresh quote. Live campaign edits, concurrent redemptions and settlement still need integration tests.
- Light verification passed on 821 Dart sources for two targeted rules, with 119 checks including 10 development settings and 6 promo validity cases. Formatter parsed changed Dart. Memory below 500 MiB. No full Flutter analysis, UI builds, SQL execution, deployment or external payments.
- Next verify migration and rollback test on isolated staging. Check owner and ordinary accounts in simultaneous sessions, offline revocation and stale settings saves. Verify every gateway entry point independently before enabling. Automatic review rejected broad billing path replacement and multi-screen inheritance changes. Existing mock billing writes need independent server isolation. No change to Moyasar Edge authorization. Do not use a production database for testing.

## 2026-12-25 | Staff desk, navigation and search

- Fixed the reported const lint in tool/check_development_payments.dart and ran its ten checks. Local commit bf3c980.
- Added team activation and multiple rights to the existing desk, restricted financial report access and added independent review for stopping and resuming eligible paid subscriptions. Requests expire after 24 hours. Dashboard reloads staff scopes periodically and clears account-specific drafts on a user change. The open subscription desk polls every 30 seconds. These are integration candidates, not verified backend behavior.
- Pending database drafts 20261225080000_owner_staff_permissions and 20261225090000_staff_subscription_review have rollback test scripts. No SQL executed. New free grants, group discounts, trial resets, all-role reporting, instant backend revocation and payment isolation remain open.
- Browser log showed four initial loads and four timeouts, not proof of four document reloads. Changed post-login order, delayed dashboard mount until gate resolution, matched history traversal targets, removed synthetic startup history pushes and the animated return line. Updated filter repaint, per-account subtab preferences, stale tab rendering, and inline skeletons for selected screens. See CLOSE_ACTIONS_AR.md.
- Verified the modern loader probe on the generated bootstrap in memory. Use the repository web build scripts for the compatibility step. Full CanvasKit may cost more download bytes. No web build, deployment or genuine browser session ran.
- Low-memory verification covers 142 isolated cases plus source checks. Full Flutter diagnostics, keyboard/device testing, post-OTP routing, repeated close/back/forward, search, subscription review, export and payment UX still need integration testing. Automatic review rejected wholesale staff lifecycle changes. The separate formatting request hit an approval quota. Available memory remained below 500 MiB.

Follow-up verification. Approval service recovered. Dart formatter parsed the edited navigation, dashboard, payment and admin sources, and formatted the new staff files. Removed unused dashboard bootstrap and tab-builder code. See CLOSE_ACTIONS_AR.md for the 77 direct close-control call sites and 25 separately classified icon references. The compatibility script was checked against the local generated bootstrap without publishing. Flutter analyzer, actual interaction and database tests remain pending.
