# Subscription work progress

## 2027-01-02 | Final review and publication safety

- The focused allowance test passed all three cases, and editor diagnostics
  reported no errors in the modified Dart files. A guarded `flutter analyze`
  attempt was skipped because the preflight measured 390 MiB, below the
  500 MiB threshold.
- Corrected the un-applied market-offer migration draft so a requester's
  instant-priority purchase no longer exempts the offerer from their own
  subscription/quota requirement. Static search confirms the draft has no
  instant-paid bypass; PostgreSQL execution and behavior tests remain absent.
- `supabase migration list --linked` still shows both `20270101231000` and
  `20270102010000` pending. The first was manually executed per the user, but
  its full remote effects are not reconciled. Docker, `pg_dump`, and `psql` are
  unavailable, so no restorable isolated database or safe SQL test exists.
  Neither migration was pushed and migration history was not repaired.
- `.github/workflows/deploy-web.yml` deploys to Firebase `live` on a push to
  `main`. Avoid pushing `main` until the release build and database behavior
  are verified; any source publication must use a separate review branch.
- No release build or database write was performed. Existing workspace edits
  remain local pending validation and safe review-branch publication.

## 2027-01-02 | Recheck after moving workspace to D:

- The workspace is at `D:\aqar_user`, but Windows reports 376 MiB free of
  2,924 MiB physical memory. Moving the repository to another drive does not
  increase available RAM; this remains below the required 500 MiB threshold.
- A later read-only process snapshot reports only 163 MiB free. The largest
  visible consumers include Chrome (271 MiB), Code (306 MiB), Defender
  (185 MiB), Dart (168 MiB) and Copilot runtime (125 MiB). Do not terminate
  them forcefully; close unneeded apps gracefully and leave Defender running.
- After the user-reported reboot, free memory measured 378 MiB. The verified
  Dart language-server process was stopped by its specific PID at the user's
  request to free resources; free memory then measured 410 MiB, still below
  threshold. No tests, build, SQL execution, or migration were attempted.
- On the latest cleanup request, the shell-session manager reported no active
  PowerShell sessions. The Dart language server was stopped by its verified
  PID, but VS Code relaunched it. Free RAM measured 307 MiB during cleanup;
  remaining substantial processes belong to VS Code, Copilot runtime, and
  Windows Defender. They were left running to preserve the editor/session and
  system protection. No tests, build, SQL execution, or migration were run.
- After the latest user-reported closure, a fresh check reports 238 MiB free of
  2,924 MiB physical memory; no
  PowerShell sessions are active. The linked migration list still shows both
  202701 versions pending. No database write was made.
- A memory-process review showed no active terminal sessions and identified
  Xbox Game Bar as an optional background app. Its verified process was stopped,
  but free RAM measured only 396 MiB afterward; VS Code, Copilot runtime and
  Defender were preserved. Still below the 500 MiB threshold; no heavy task ran.
- A later check found Edge running with `--no-startup-window`; its verified
  process tree was closed under the user's request to stop background apps.
  Free RAM measured 464 MiB during cleanup, still below threshold. Linked
  migration history continues to show both 202701 versions pending. No tests or
  database writes were performed.
- A subsequent check measured 580 MiB, and the restarted Xbox Game Bar was
  stopped by its verified PID. A guarded pre-test check then measured 439 MiB,
  so the focused Flutter test was skipped before startup. No active terminal
  sessions were present; no database writes were made.
- On the next attempt, memory measured 543 MiB; Xbox Game Bar was stopped
  again, and the guarded test started with 527 MiB available. The focused
  `individual_market_offer_allowance_test.dart` passed all three cases. Memory
  measured 857 MiB afterward. Completed PowerShell sessions 172, 173 and 174
  were stopped; the shell-session list is now empty. No SQL or migration ran.
- A read-only `supabase migration list --linked` succeeded and still shows
  `20270101231000` and `20270102010000` pending remotely. The first was
  previously reported manually executed by the user; the second remains an
  untested local draft. No push or migration-history repair was run.
- Per the acceptance checklist, no database write or heavy Flutter analysis,
  build, or test was attempted: there is no verified, restorable isolated
  development copy, and available RAM is still below threshold. No code files
  were changed in this recheck; existing worktree edits remain preserved.
- Next: free at least 500 MiB of physical memory, then reconcile the complete
  remote schema and migration effects on a restorable isolated development
  copy before tests or migration. Recheck RAM before each heavy operation.

## 2027-01-02 | Corrective market-offer migration draft

- The user confirmed the linked project is still in development and requested
  applying the migrations there. Current CLI metadata identifies the linked
  project as `Aqar-Reliable`; migration history still has both 202701 files
  pending. A dry run listed both files without applying either. Available
  memory measured 362 MiB, below the 500 MiB project limit, so migration and
  database tests are paused; no remote write was made.
- Added `20270102010000_restore_market_offer_gate_and_billing.sql` as a new
  forward migration; the manually executed `20270101231000` file was left
  unchanged. The draft restores the request subscription gate and instant-paid
  exception, records bypass usage when the admin gate is disabled, bills main
  plan usage to the allowance's billing owner, and tries regular quota before
  one-use credits.
- The draft adds `billing_user_id` to offer usage events and backfills it from
  each event's subscription owner, so existing event counts can align with the
  allowance RPC. Editor diagnostics reported no errors and whitespace checks
  passed. SQL execution/tests were not run: no isolated staging database is
  available and the latest measured free memory was below 500 MiB.
- The corrective draft is local only. No migration was pushed or repaired in
  remote history; compare/test it on a restorable non-production copy before
  applying it to the only linked database.
- `supabase db push --linked --dry-run` completed without writes and listed
  both `20270101231000_scope_deal_subscription_to_market_requests.sql` and
  `20270102010000_restore_market_offer_gate_and_billing.sql` as pending. The
  first was manually executed per the user but is unrecorded; the second is
  untested. No actual push was run.

## 2027-01-02 | Linked database migration preflight

- The user clarified there is only one database and requested applying the
  migration. The linked project metadata still does not identify its
  environment, and no restorable backup or verified non-production copy is
  available. A review of the selected migration also confirms its request
  offer path calls quota consumption without the platform subscription gate,
  so applying it as-is would not meet the requested gate behavior.
- Workspace editor diagnostics currently report no errors. Available memory
  measured 258 MiB, below the 500 MiB threshold; no heavy Flutter test,
  analysis, or build was run.
- Read-only `supabase migration list --linked` succeeded. It shows local and
  remote history aligned through `20261230100000`; the local
  `20270101231000` version is absent from remote history. The user supplied
  the successful result of executing the full SQL manually
  (`Success. No rows returned`), so do not rerun the migration.
- Supabase project metadata lists one linked active project, `Aqar-Reliable`,
  with no staging/test project identified. The active project environment and
  full remote migration effects have not been independently verified. A
  read-only SQL result supplied by the user confirms the remote definitions
  of the offer submission, usage, single-credit, allowance, and gate helper
  functions. The submission function matches the local 202701 migration and
  calls usage without checking the gate; single-credit consumption uses the
  caller UID while main-plan allowance is counted against the billing owner.
  The remaining migration effects still need comparison. No migration was
  pushed by the agent and no migration-history repair was run.
- The local corrective draft addresses the missing admin gate and team billing
  mismatch, but still needs SQL behavior tests and complete remote schema
  reconciliation. Do not apply it to the linked project until it is tested on
  an isolated, restorable non-production database.
- Available memory was below 500 MiB; no Flutter tests/build were run. No
  payment was processed and no deployment was made.

## 2027-01-02 | Usage tab coverage and refresh

- Added the usage tab to subscription navigation for all account roles, not
  only marketing accounts. The usage screen no longer exits early when there
  is no main subscription, so server-reported one-time offer credits and
  listing allowance data remain visible; it now explains when no main or
  one-time market-offer balance exists.
- The screen listens for subscription Realtime events and reloads its data.
  A generation guard prevents an older overlapping refresh from overwriting a
  newer allowance snapshot.
- Formatted the touched Dart files. Editor diagnostics reported no errors,
  and `git diff --check` passed. Available RAM fell to approximately 369 MiB;
  Flutter tests, full analysis, database migration, payment verification and
  deployment were not run.
- Still unresolved: the SQL draft for team billing and deduction order is not
  tested; the desktop requirement switch is not enforced by the reported
  migration; test Moyasar requires a verified, isolated server setting. No
  production readiness claim.

## 2027-01-02 | Resource check before focused test

- No active PowerShell tool sessions or background agents were present at the
  initial check; reported available RAM briefly measured 521 MiB. Before the
  focused test could start, its in-process preflight measured 365 MiB and
  correctly refused to run. No test result was produced.
- No VS Code, Copilot, system, or active Dart services were terminated.

## 2027-01-02 | PowerShell terminal closure

- At the user's request, closed the verified VS Code PowerShell Editor Services
  process (PID 3396); it had no child processes. No other PowerShell shell or
  background agent was active. Available RAM rose from 190 MiB to 235 MiB.
- Did not stop VS Code, Copilot, Defender, or the active Dart language server;
  stopping those could interrupt the editor/project and Dart is automatically
  restarted by VS Code. No files or caches were deleted.
- RAM remains below 500 MiB; tests, migrations and deployment remain stopped.

## 2027-01-02 | Dart server restart after resource release

- With the user's authorization, stopped only the verified Dart VS Code
  language-server PID. VS Code immediately started a replacement for the
  workspace; it grew to approximately 344 MiB. Available RAM then measured
  240 MiB, so repeated termination would disrupt editor diagnostics without
  providing stable test capacity.
- The PowerShell VS Code extension host had no child process at inspection,
  but remains the user's editor terminal service; it was left running to avoid
  interrupting terminal work. No source files were changed by the process
  stop. `git diff --check` passed.
- No test, migration, payment or deployment was performed. Next: free stable
  memory outside active editor/runtime processes, then run the focused tests;
  reconcile and validate migrations only against a verified isolated staging
  database and backup.

## 2027-01-02 | Earlier resource-release method

- Reviewed the 2026-12-30 session: it reported stopping idle Dart servers and
  two terminals, including a VS Code PowerShell extension terminal. This is
  distinct from the separate npm/Scoop disk-cache cleanup.
- This session has no active task-owned shell. The current Dart and PowerShell
  candidates are children of VS Code; ownership by this task and idleness were
  not established. They were not stopped on the shared machine. Available RAM
  measured approximately 217 MiB, below the 500 MiB project threshold.
- A new unrelated worktree change appeared in `lib/l10n/app_localizations.dart`;
  it was preserved. No tests, migrations, payments, or deployment were run.
  Next: obtain stable free memory, then rerun the focused test and reconcile and
  test the database on an isolated non-production copy before release.

## 2027-01-01 | Prior cleanup method and focused test attempt

- Reviewed prior session history: the earlier cleanup removed npm and Scoop
  download caches and recovered disk space, not enough available RAM for the
  500 MiB threshold. A later migration reconciliation was tested and approved
  at that time; it does not establish the current remote migration state.
- Free RAM briefly reached approximately 550 MiB. Started the focused
  `flutter test --no-pub test\individual_market_offer_allowance_test.dart`
  and stopped its process tree when free RAM dropped to 458 MiB. No test
  result was obtained, and it must not be reported as passed.
- Removed only a temporary tool-output file created during this review. Did not
  remove project caches, terminate unrelated processes, migrate the database,
  run payments, or deploy. Next: restore sufficient stable RAM, rerun the
  focused tests, and verify an isolated staging schema and backup before any
  migration or release.

## 2027-01-01 | Storage, memory and migration safety check

- Available physical memory was 219 MiB; C: had 19.5 GiB and D: had 40.7 GiB
  free. The limiting resource for the pending tests remains RAM, not disk.
- No task-owned background shell was active. A read-only process check showed
  VS Code and its supporting runtime among the largest consumers; stopping
  them could disrupt the shared session. No processes were terminated.
- `C:\Windows.old` was absent. The project build and Dart tool directories
  exist, but their contents and ownership were not established as disposable;
  no caches, build outputs, or unrelated files were deleted. The session files
  directory had no visible entries.
- Database environment and migration history remain unverified. Historical
  migrations may already be reflected in the schema despite missing history;
  no blanket push or database operation was performed. The user-reported SQL
  success remains unverified independently.
- No tests, builds, payments or production deployment were run. Next: restore
  available RAM, identify a verified isolated staging database with a
  restorable backup, reconcile migration history against its schema, and test
  the remaining subscription and payment changes before considering production.

## 2027-01-01 | Verification and resource check

- Available physical memory was 255 MiB, below the 500 MiB project threshold;
  drive D: had 40.7 GiB free. Storage capacity is not the observed blocker.
  No task-owned background shell was active. No unrelated process or cache
  was closed or deleted.
- Editor diagnostics reported no errors in the checkout, usage details,
  home actions, platform panel, paywall or request sheet. `git diff --check`
  passed. These checks do not replace Flutter analysis, tests, builds, database
  verification or an end-to-end payment test; none of those were run.
- The open functional gaps and the unverified reported SQL execution remain
  as documented below. Next: restore available memory above the threshold,
  verify an isolated non-production database and test-payment environment,
  then implement and test the remaining usage, quota, admin and payment work.

## 2027-01-01 | Usage-tab review and checkout lint

- Corrected `restrictedBuild` to `const` in the checkout screen; it still
  enforces the same debug and non-production requirements. Editor diagnostics
  show no errors in that screen or the home-action file. `git diff --check`
  passed; no Flutter analysis, tests or build were run.
- Preliminary review only: the usage tab is currently added for marketing
  accounts; its details screen returns early when there is no current
  subscription, potentially hiding an eligible one-time offer credit. It
  loads on initialization or manual pull-to-refresh rather than demonstrating
  immediate synchronization after a purchase. Team offer figures also retain
  the previously documented billing-owner/consumption mismatch. These issues
  have not been fixed or tested.
- The desktop switch, privileged grants/delegated deals, notifications and
  test-payment flow remain unimplemented or unverified as noted below. No new
  migration, database operation, payment or deployment was performed.
- Available memory during this batch was approximately 240–310 MiB, below the
  500 MiB project threshold. No task-owned background shell was running;
  unrelated processes were not terminated. Stop heavy work until memory is
  restored.
- Next: with sufficient memory, review all usage data sources and account
  variants, repair the quota and refresh contract on verified staging, design
  audited platform grants and notifications, and run targeted Flutter,
  database and isolated Moyasar integration tests before release.

## 2027-01-01 | Deal allowance confirmation and desktop switch

- User reports executing `20270101231000_scope_deal_subscription_to_market_requests.sql`
  successfully ("Success. No rows returned"). The target database, remote
  function definitions and migration-history record have not been independently
  verified; do not assume it was tested on staging or push it again.
- The reported SQL enforces request quota unconditionally and does not consult
  the desktop subscription-requirement switch. Consequently the existing
  desktop panel cannot currently be relied on to enable or disable that rule.
- The unified allowance can resolve an organization billing owner while the
  legacy consumption path uses the current user; per-plan and team figures are
  not yet verified against actual consumption. Do not promise which plan will
  be charged from a client-side snapshot.
- Available memory at the start of this batch was approximately 219 MiB,
  below 500 MiB. No heavy tests, database changes, payments, production
  deployment or unrelated-process termination were performed.
- Added a request-offer confirmation summary in the existing home dialog.
  Individual totals are a server snapshot; marketing/team totals are withheld
  because the display and consumption billing owners may differ. The dialog
  warns that one credit may be used only on successful submission and that
  the balance may change.
- Updated the Windows panel to identify the displayed value as a saved setting
  and warn that request-offer enforcement is not yet linked to it. This is a
  warning, not a server-side policy fix.
- `git diff --check` passed. Editor diagnostics for the desktop panel showed
  no errors, but diagnostics for the home action file remained stale after a
  corrected intermediate edit; compilation and the requested `const` warning
  could not be verified. No Flutter tests or visual checks were run. Moyasar
  activation and the full per-plan/one-time history remain unimplemented.
- Next: restore memory, reconcile the target schema and isolate a non-production
  database, then test the switch, atomic quota consumption and Moyasar test
  payment end to end before deployment.

## 2027-01-01 | Home deal scope and test-payment review

- Corrected the missing paywall import and removed the unused request-sheet
  allowance cache; eligibility is rechecked when the action is pressed.
- Included the one-deal operation credit in the marketing offer-plan filter.
  An unlimited allowance no longer grants access when the server reports no
  subscription, and a marketing trial no longer bypasses a finite quota.
  Added three focused allowance tests, not yet run. After successful purchase,
  the subscription page now returns to the original offer without opening a
  second offer flow.
- The previous batch was not Home-only: it also changed the request details
  sheet, listing contact flow, shared role gate and server RPCs. The new
  migration affects every caller of those RPCs. User clarified that all users,
  including other marketers without a subscription, may apply to published
  listings from Home or listing details; request offers require an eligible
  active subscription with quota or a one-time credit.
- Moyasar test checkout is blocked unless the client is a non-production debug
  build and server-backed development settings are enabled. The local settings
  migration requires an explicit non-production server opt-in. Server-side
  billing isolation and deployed settings have not been verified. Saved-card
  web 3DS currently opens a popup; it is not an entirely embedded flow. The
  subscription checkout now distinguishes restricted build, unavailable
  settings and disabled settings, with a retry when applicable. It does not
  enable test payments or bypass the server.
- Outstanding: the unified allowance resolves the organization's billing owner,
  while the legacy consumption path uses the current user. Team quota display
  and consumption may therefore disagree and must be reconciled and tested on
  an isolated database before claiming the requested behavior works for teams.
  The earlier draft migration no longer recreates the removed one-argument sale
  overload, which could conflict with the existing defaulted overload.
- Verified: source review, editor diagnostics on changed files and
  `git diff --check`; available memory dropped
  below 500 MiB (approximately 266 MiB). No Flutter analysis, tests, build,
  database changes or payments were run. Release remains unverified.
- Next: verify schema and team quota handling on isolated staging, verify the
  non-production test-payment backend and embedded 3DS feasibility, then run
  targeted tests when memory permits. No production migration or deployment.

## 2027-01-01 | Home deal offers and role-aware subscription gate

- Home listing offers are available to every signed-in account type without a
  deal subscription; owners and the listing publisher remain excluded. The
  Home request button now opens the offer flow directly, where every account
  type (including instant-priority requests) must have an eligible quota.
- The request paywall uses a solid-color surface hierarchy, clear status copy
  and monthly/yearly/one-time choices, then opens the plans for the account's
  role. The server migration scopes quota enforcement to request offers,
  removes the global-toggle and instant-request bypasses, and avoids a second
  active-subscription check when closing a deal (so one-time credits work).
  Property sales remain ungated.
- Database migration not run; no production database changed. Requires a
  verified, seeded non-production database before execution.
- Verified: source inspection and `git diff --check`. Available memory was
  437 MiB (<500 MiB), so Flutter analysis/tests/build and database validation
  were not run; this change is not release-ready.
- Next: restore memory, test ordinary/marketing roles and monthly/yearly/
  one-time access (including instant-priority requests) on isolated staging,
  execute the migration there, then run targeted Flutter checks.

## 2026-12-30 | Short-feed comments

- Comments sheet (`lib/widgets/shorts_comments_sheet.dart`) lifts above the
  keyboard (the sheet wrapper zeroed insets, so it never moved).
- Send is optimistic with a duplicate guard; on failure the text returns with
  an error. A network failure no longer saves the comment locally in silence.
- Own-comment badge was «صفقتي», now «أنت»/"You".
- Migration `20261230100000` is now **applied to production** (supersedes the
  "pending" note below).
- Tested: analyze on changed files, full suite 398/398.
- Unverified: real iOS/Android phone keyboard.
- Open: comments on market requests are still device-only (the table has only
  `property_id`); needs a new migration.
- Windows desktop build needs Visual Studio (not installed here); a GitHub
  Actions Windows job would be the alternative.

## 2026-12-30 | Bars over last card, calm reveal, publish upload failure

- Bottom bar re-appeared at the end of a list and clipped the last card's
  buttons; it now stays hidden there (the add button slides away too) and
  returns on reverse scroll. Short lists never hide it.
- Top bar no longer pushes content: scroll offset is corrected per frame.
  Visibility uses notifiers, so the dashboard is not rebuilt on each toggle.
- Publish failed with "could not upload to storage": `upsert: true` needs a
  storage SELECT policy that does not exist. Unique-name uploads no longer
  upsert. Reproduced and confirmed on the local test database.
- **Pending migration** `20261230100000_storage_own_media_access.sql` (not
  applied to production): needed for replacing the profile photo, occasion
  theme images and photographer uploads. Publishing does not depend on it.
- Unverified: no device click-through; real publish from a phone.

## 2026-12-30 | Floating add button, touch scroll bars, test repairs

- The add button had been limited to Home with the bottom bar hidden. It now
  floats above the bar on Home, my page, my ads/requests and my desk, shows its
  label on each Home visit or refresh, then collapses, and tucks to the edge
  while scrolling. Guests get the guest add flow.
- Top and bottom bars use one touch-only rule (`TouchScrollChrome`): 10 px of
  accumulated drag hides, reverse drag or stop shows; mouse never moves them.
- Gifts: sun/moon beside the greeting; themed progress, sheets, menus,
  tooltips.
- Fixed: a corrupt image in shorts export threw `RangeError`. Updated two stale
  tests (OTP auto-capture removal; selected-offer requests stay on Home).
- Checked: analyze on changed files (no issues); full suite 394/397 before the
  three repairs, affected files 35/35 after. No migration.
- Unverified: no device or browser click-through.

## 2026-12-30 | Membership tiers, password affixes, greeting, shorts authors

- Migration `20261230090000_partner_membership.sql` applied to the linked
  production project; `supabase/tests/partner_membership.sql` (8 checks) passed
  on a local copy first. Anon check: public card returns 200, own-membership
  RPC is denied.
- Member numbers use a new `AQ-` sequence; `users_profiles.public_member_id`
  is an organisation join code and is not exposed. Platform staff have no
  membership.
- Touch password fields: lock, eye, caps glyph. Greeting follows Saudi time and
  updates live. Narrow-screen names shorten; trade names wrap. Shorts show the
  publisher and avatar; a tap opens the public partner card.
- Checked: analyze on changed Dart files (no issues); greeting/name/membership
  and caps-lock tests (36/36 passed).
- Unverified: no device or browser click-through; soft-keyboard shift state is
  not readable, so the glyph follows the typed letters.
- Limits: tiers refresh when viewed (no cron); peer ratings count only from
  three raters because any signed-in user can rate.
- Next: try the deployed site on a phone; native builds only when requested.

## 2026-12-30 | Deal cards, toggle filters, instant search, touch swipe-back

- Migration `20261230080000_restore_hidden_deal_cards.sql` applied to the
  linked production project; `supabase/tests/restore_hidden_deal_cards.sql`
  passed first. Withdrawn cards the user did not return to Home stay hidden and
  can be restored from advanced search (hidden); a second withdrawal is final.
- Completed deals are excluded from Home and shorts, including own cards.
- Filters repaint at once (dashboard filter signature); a second tap clears the
  chip. Cart panes and page tabs stay as navigation.
- Instant search: payment history, promo redemptions, national address (from
  four characters or a short address, debounced).
- Swipe-back now accepts touch on every platform; mouse drags are ignored.
- Checked: `flutter analyze --no-pub` on 37 changed files (no issues);
  swipe, close and web navigation tests (23/23 passed).
- Unverified: no phone, tablet, iOS or smart-screen run; filters not clicked
  through in a browser. Release is web only (push to `main`), no APK/IPA.
- Next: try the deployed site on a phone; native builds only when requested.

## 2026-12-30 | Central swipe-back and chat open targets

- Swipe-back: `lib/core/gestures/app_swipe_back.dart`, mounted once in
  `lib/main.dart`; replaces the dashboard-only swipe. Toggle stays in Settings
  navigation gestures (default on).
- Chat: property links open the property thread; listing owner/marketer opens
  the chosen counterparty; opening text only on an empty conversation; no
  auto-send from marketer request details.
- Added after audit: Android system back at tab level returns to the previous
  tab; settings sections remember scroll; forms/payments reload silently;
  notification and campaign targets open above the current screen without a
  home/my-ads refetch.
- Checked: `flutter analyze --no-pub` on all changed Dart files (no issues);
  `app_swipe_back_test`, `close_keeps_place_test`,
  `web_navigation_regression_test` (22/22 passed).
- Unverified: no device or browser check; audits were not exhaustive.
- Limits: browser back does not switch main tabs; the setting cannot disable
  the Android system gesture; non-dismissible dialogs ignore the swipe;
  closing a receipt also closes checkout (avoids double payment);
  listing-request chat without a property has no request context. Mobile
  viewing-request push opens only the property and mobile payment push does
  nothing: needs `supabase/functions/send_push` change and approved deploy.
- Next: check on a phone and in a browser. No migration. Not committed or
  deployed.

## 2026-12-30 | Web close button rebuilt the dashboard

- Cause: closing a page calls `history.back()`; the Flutter web engine answers
  with `pushRoute` for the current path, which pushed a fresh dashboard over the
  previous page (map, invoice, and other in-app pages).
- Fix: `didPushRouteInformation` in `lib/main.dart` consumes it on web only.
- Tested: analyzer on changed files and `web_navigation_regression_test.dart`.
- Unverified: live browser check of map close, invoice close and browser back.
  Not deployed.
- Next: build web, verify in a browser, then deploy with approval.
- Follow-up (close no longer refreshes): contract chat never reloads; permits
  and photographer plans reload only after a submit/purchase; "My desk" keeps
  visited tabs alive, so closing Payments does not rebuild the previous tab.
  Analyzer and tests not yet run for this follow-up (free RAM below 500 MB).
- Close-path audit: card lists keep scroll on data changes; shorts feed pauses
  under details; chat inbox, settings, notifications, request status, member
  and enrollment screens refresh silently; notification hub and bottom sheets
  stay open behind the pages they launch; closing the listing wizard stays on
  the license page; tour replay restores the previous tab.
- Checked: `dart format --output=none` parse, read-only diff review, new test
  assertions (by script). Not run: `flutter analyze`, Flutter tests, browser
  and device checks. The audit is not proof that every close path is covered.
- Remaining: Home feed and "My page" keep the pixel offset, so rows inserted
  above can shift the visible card (needs a card anchor); a property/campaign
  link from the communication hub still returns to the dashboard.

## 2026-12-30 | Profile privilege protection and role separation

- `20261230070000_protect_profile_privileges.sql` passed eight cases on a local
  schema copy and was applied to production with approval.
- App: platform tools and notification navigation follow the ops surface;
  market gates skip it; desk lists refresh about every 32 seconds; a failed
  staff check no longer drops staff to the refusal screen, which now offers
  retry and contact actions. Staff on web/mobile remain ordinary users.
- Targeted `dart analyze` is clean; the web deploy of `ddc3200` succeeded and
  the site returned 200.
- The migration replay workflow (branch `ci/migration-replay`) fails on an empty
  database: the first migration expects `public.users_profiles`, so a baseline
  schema is missing.
- Unverified: device testing on Windows, mobile and web.
- Next: build the Windows desktop app and test with staff and market accounts.

## 2026-12-30 | Broken database functions repaired

- `20261230060000_fix_broken_functions.sql` passed runtime calls on a
  schema-only local copy (PostgreSQL 19), then was applied with approval.
- Remote lint leaves three guarded findings (temp table, column check,
  exception handler). The request-code fallback in `submit_photographer_offer`
  is silently ineffective.
- Platform management (`platform_staff`, Windows desktop) is separate from
  account teams; `is_platform_manager()` reads platform staff only.
- Unverified: app screens against the repaired functions.
- Next: user tests the web and desktop app; review column-level write access.

## 2026-12-30 | Migration reconciliation completed

- Tested: pending migrations against a local schema copy, then the 10 missing
  ones against a local copy of real data (PostgreSQL 19; server is 17).
- Applied with approval: 9 versions repaired as applied, 10 pushed. Dry run
  reports the remote is up to date; no public table is without RLS.
- A structure diff misses data-only changes (realtime publication); check those
  on the live database before marking a migration as applied.
- Unverified: app screens against the new database functions, backup restore.
- Next: user tests the web app; review remaining database function defects.

## 2026-12-25 | Migration reconciliation checkpoint

- User asked to continue with a local schema-only baseline. PostgreSQL is not
  installed (Scoop offers 18.3, suitable for dumping version 17). After the
  user reported closing the browsers, free RAM was 242 MiB (Edge background
  processes still used 182 MB), below the 500 MiB threshold, so nothing was
  installed or dumped. Next: restart, open only VS Code, recheck memory, then
  install and take the schema-only dump outside the repository.
- Disposable replay on GitHub Actions (branch ci/migration-replay, run
  52650477213, no secrets) failed at the first file,
  20250610000000_wathq_integration_tables.sql: public.users_profiles does not
  exist. The migration chain cannot rebuild the database from empty because
  base tables are not in it; no pending migration was tested. Next: obtain a
  schema-only baseline of the linked database and keep it out of this public
  repository, then test pending migrations against it in isolation.
- User asked to free memory and disk space. Cleared npm and scoop download
  caches only; no project, personal or backup files were deleted. C: rose from
  14.96 to 15.38 GiB free. The machine has 2,924 MiB total RAM; free RAM was
  363 MiB afterwards, mostly used by VS Code and browsers. Running the local
  Supabase Docker stack on this machine is not realistic. Candidate next step
  (not verified): test the migration chain on an ephemeral database in GitHub
  Actions, on a non-main branch so Firebase deployment is not triggered.
- User requested staged, safe application of all migrations. Read-only
  preflight measured 149 MiB available RAM, 14.96 GiB free on C: and 41 GiB
  on D:. The latest completed physical backup remains 2026-12-29 21:25:18
  UTC and there are no listed test branches. A fresh linked dry run failed
  before inspection with Supabase login-role HTTP 520; the earlier successful
  dry run listed 18 before the new employees migration was added, so the
  present pending count is unverified. No migration or repair was performed.
  Next restore memory, establish isolated testing and a current verified
  backup, then retry read-only inspection and reconcile each migration.
- Added the requested employees table definition to the user's previously
  empty 20261230004708 migration. RLS is enabled with no client access
  policies; intended access rules still need definition and testing. The
  remote table's existence was not checked, and the migration was not run.
  Memory was 175 MiB; isolated database testing, current backup validation,
  reconciliation, and separate production approval remain prerequisites.
- User requested reconciling and testing migrations individually. The first
  unrecorded file, 20261219034000_hide_listing_after_deal_accept.sql, only
  drops the named reservations trigger and its zero-argument function.
  Their live existence, listing behavior and dependencies remain unverified;
  no migration or history repair was performed. The newest listed physical
  backup is still from 2026-12-29 21:25:18 UTC, before a known later gate
  update; restore remains untested. Free local memory was 125 MiB, and no
  verified isolated database or local PostgreSQL tools are available. Next:
  inspect those object identities read-only, then validate behavior in
  isolated staging and secure a current restorable backup before any changes.
- The user supplied a read-only SQL result for 20261219034000: reservations
  exists, while both the named trigger and zero-argument function are absent.
  This matches the migration's target object state, but does not prove listing
  behavior or test execution. No history entry was repaired or migration run.
- The user authorized checking and presenting staging costs, not creating a
  paid project. Supabase's published pricing lists Micro compute at $0.01344
  per hour, approximately $10 per month, with paid organizations receiving
  $10 monthly compute credit across projects; other usage may incur charges.
  Actual billing and available credits for this organization were not
  verified. Obtain separate cost approval before paid project creation.
- 2026-12-30 after the user's CLI login: `supabase projects list` confirmed
  the existing linked project, and `supabase db push --dry-run --linked`
  connected successfully and listed the same 18 unrecorded migrations.
  The dry run applied no migrations and does not determine whether manually
  executed SQL is equivalent. Available local memory was 87 MiB, so heavy
  work remains stopped. No repair, migration push, restore or deployment
  was performed; isolated testing and a current restorable backup remain
  prerequisites.
- 2026-12-30 backup recheck: the user reported upgrading the Supabase plan.
  The linked project's CLI now lists seven completed physical backups; the
  latest is 2026-12-29 21:25:18 UTC, matching the user's Studio screenshot.
  It predates the gate row's previously reported 23:37:37 UTC update and
  therefore is not a verified backup of the current post-migration state.
  Restore has not been tested; Studio warns that storage objects are excluded.
  No restore, migration, project creation, or deployment was performed.
  Available memory is now 200 MiB. The user's project-creation authorization
  was limited to a free project, so do not create an additional project under
  the upgraded plan without separately confirming cost and approval.
- 2026-12-30 reconciliation recheck: available memory was 277 MiB; only the
  linked Aqar-Reliable project is listed, and its branch list is empty. The
  user reported manually executing 20261230020000 and 20261230021000; their
  history entries remain absent in the previous CLI check, which does not
  establish schema equivalence. The former file was also changed after the
  initial commit, so its original manually applied body needs comparison.
  Inspection of the latter file found that its offer trigger does not consume
  the atomic authorization before recording quota, and that authenticated
  users are granted execute on a security-definer bypass-recording function
  accepting a user and asset. Verify actual deployed definitions and grants;
  do not rely on earlier assurances that deal gating and accounting are fully
  correct. No database changes or integration tests were performed. Next:
  verify a restorable backup and isolated staging with external side effects
  disabled, reconcile deployed bodies and migration history, and test fixes
  before separate approval for production changes.
- Follow-up read-only backup discovery: the user reported no known verified
  backup and was unsure whether external integrations are isolated. Supabase
  physical backup listing returned WALG=true, PITR=false and zero earliest
  and latest timestamps; this does not establish an available or restorable
  backup. A filename search in the workspace found no recognizable backup or
  dump files; migration SQL and snapshot-named source files are not backups.
  No backup was restored, and no database or deployment changes were made.
- The user authorized creating a separate empty test project only if free.
  CLI project metadata does not establish the organization's billing plan;
  Supabase pricing says extra projects on paid plans incur compute costs.
  The user subsequently identified the organization's plan as Free, but
  billing was not independently verified. Available memory then measured
  256 MiB, below the heavy-work threshold. No project was created. Next
  restore sufficient memory, independently confirm eligibility and cost, and
  establish isolated testing and a verifiable backup before reconciliation.
- Database reconciliation preflight on 2026-12-30 found the linked project
  Aqar-Reliable (czfvqhepsqkgsrfnknwm). Supabase migration history reports 18
  local migrations pending, including 20261230020000 and 20261230021000.
  They cannot be described as fully deployed from migration-history evidence
  alone. A manual SQL execution of 20261230021000 was reported successful,
  but remote object verification remains pending. No automatic migration push
  was executed. A pre-migration schema dump could not run because Docker was
  unavailable, and linked database lint failed PostgreSQL CLI password auth.
  Do not push the pending migrations until a restorable backup is verified,
  remote objects are reconciled and a separate production approval is confirmed.
- Corrected the deal-completion policy migration: the default now means
  subscriptions are not required. Toggling ON means require an active
  subscription/allowance for deal actions; toggling OFF immediately removes
  the requirement for all account types. The server migration records
  owner/direct changes, delegated pending requests, approvals/rejections and
  history. Existing bypass periods are recorded by user and asset, so later
  subscription enforcement does not retroactively consume or refund those
  deals. No refund or monetary wallet transfer is invented; only existing
  subscription allowance behavior is resumed. Migration
  20261230021000_deal_completion_subscription_policy.sql remains unexecuted
  until the database environment is explicitly verified.
- Added development OTP consistency for login, device removal and fast/PIN
  settings dialogs. Release builds now pass explicit INTERNAL_OTP and PROD
  compile-time values; internal codes are shown only when INTERNAL_OTP=true
  and PROD=false. External/SMS behavior remains distinct and unexposed.
- Added a local deal-completion gate migration draft
  20261230020000_development_deal_completion_gate.sql. It defaults the
  development gate to enabled for all account types, adds owner approval for
  staff activation/disable requests, in-app notifications, audit records and
  realtime refresh. The migration was not executed against production or a
  verified isolated database. Added the existing platform desktop billing
  tab control and client/server gate reads; full database and UI integration
  remain unverified until migration application and isolated testing.
- Added an explicit INTERNAL_OTP compile-time switch for development web
  releases. The workflow passes PROD and INTERNAL_OTP from GitHub repository
  variables, so OTP display is enabled only for internal development builds
  and remains blocked when PROD=true. The server must still allow the internal
  OTP provider and peek RPC; external production OTP is not exposed by Flutter.
- Fixed the web deployment build gate: the workflow now builds when
  SHORTS_VIDEO_WATERMARK_URL is absent. The Flutter app keeps the
  video-download action hidden until a verified HTTPS service URL is configured.
  The GitHub repository still lacks GCP deployment credentials and the service
  URL, so Cloud Run and production media export remain unconfigured.
- User identified Firebase project eaqar-mawthuq and confirmed they can access
  Google Cloud with project and billing administration privileges. Assistant
  access is not yet established: gcloud and GitHub deployment variables remain
  unavailable. Memory subsequently measured 260 MiB. No cloud configuration,
  isolated database, migration, build or deployment was performed. Next restore
  at least 500 MiB available and establish authorized access without sharing
  credentials in chat.
- User again requested completing the work and publishing a new version.
  Rechecked the worktree and deployment prerequisites: 30 local commits are
  ahead of origin/main, available memory is 371 MiB, and Docker, FFmpeg and
  gcloud are unavailable. GitHub repository variables and the required GCP
  OIDC secrets remain absent. The most recent Firebase workflow successes
  predate these local commits and do not verify them. No build, migration or
  deployment was performed. Next: restore sufficient resources, provide
  authorized GCP access and an isolated non-production database, then verify
  the video service, migrations and release before any production change.
- Rechecked the linked migration history read-only: 16 local versions remain
  unrecorded, from 20261219034000 through 20261225100000. An absent history
  entry does not prove that the migration's objects or effects are absent.
  Earlier checks found manually applied objects and unverified changes to
  permissions, payments and participant visibility. No migration, history
  repair, fixture write or production deployment was performed.
- Refreshed origin/main: the local branch is 29 commits ahead and pushing it
  triggers Firebase Hosting automatically. GitHub has no repository
  variables, including SHORTS_VIDEO_WATERMARK_URL, and the GCP OIDC secrets
  for deploying the new video service are absent. Node tests passed 6 with
  the FFmpeg smoke test skipped; Flutter analysis/build and deployed video
  export remain unverified. Available memory was 263 MiB; Docker and psql
  were unavailable. Next dependencies: verify an isolated non-production
  database and restorable backup, test and reconcile each migration, and
  configure and verify the video service before a separately approved
  production migration or deployment.
- User requested applying every unrecorded migration to the current database.
  Not executed: available memory was 293 MiB, and prior read-only checks show
  non-idempotent create statements for objects that already exist, an existing
  payment-intent RPC that would be replaced, and unresolved access behavior in
  the deal-visibility migration. No verified restorable backup or isolated
  test is available. Do not blanket-push or manually mark versions applied;
  next prerequisite is schema reconciliation plus isolated migration tests
  and a verified backup.
- User requested remote/cloud isolation. Supabase documentation confirms
  branches have separate credentials and no production data by default, but
  copy deployed Edge Functions/configuration and enable database webhooks;
  they may also build schema from incomplete migration history. A branch is
  not yet verified safe for this project. A separate empty project is another
  candidate, subject to quota/cost and verifying disabled live integrations
  before migrations. Available local memory was 263 MiB; no cloud project or
  branch was created and no test or production migration was run.
- User suggested isolating tests on D:. The drive has approximately 41 GiB
  free, but available RAM was 486 MiB and then 404 MiB, below the working
  threshold; Docker and psql are unavailable. A directory alone does not
  isolate database jobs, webhooks or external payment connections. No database
  or deployment change was made; recheck resources and establish a verified
  isolated database before running tests.
- Rechecked available memory for the requested final preview and migration
  workflow: 278 MiB. No new build, isolated database test, backup
  verification or production migration was performed. The next dependency
  remains sufficient resources and a verified isolated test environment.
- User requested an app preview. A HEAD request to the configured hosted web
  app returned HTTP 200; no app flow was exercised. The existing local web
  build predates the current changes and available memory was 214 MiB, so no
  new build was started. The hosted app is potentially live and does not
  establish that local changes or pending database migrations are deployed;
  avoid real payments and write-side tests without isolation.
- With the user's permission, sent a graceful close request to the current
  account's Chrome window and confirmed the browser process exited. Available
  memory rose briefly to 431 MiB and then measured 411 MiB, still below the
  500 MB minimum. VS Code, Copilot, system and other users' processes were not
  stopped. No database changes, tests or backup operations were performed.
- User requested freeing resources and rechecking. Available memory was
  294 MiB; no programs or other users' processes were stopped. The assistant
  has no running shell jobs to release. Heavy work remains blocked until at
  least 500 MB is available; no migration or database test was run.
- Rechecked available memory: 331 MiB, subsequently 234 MiB, still below the 500 MB threshold.
  The Supabase CLI supports creating a standalone project, but no project was
  provisioned and no database tests or backup restoration were run. Next,
  after resources recover, establish and verify isolation before testing;
  verified production backup and separate approval remain prerequisites.
- Latest resource check: 248 MiB free, below the 500 MB minimum. Continue only
  lightweight inspection; provisioning and migration testing remain blocked.
  No production migration or history repair has been executed.
- User is unsure whether the available test environment is isolated. Treat it
  as potentially live until project identity, scheduled jobs and all outbound
  payment/notification integrations are independently verified. Do not execute
  fixture writes or migrations there; no new database writes were performed.
- User-provided fixture-schema metadata shows the request/property tables have
  enabled saved-search notification triggers and quota/inventory triggers;
  offers also have quota and deal-slot triggers. Never create fixture rows in
  the linked database, even inside a rollback-only transaction: external
  effects cannot be assumed reversible. Use synthetic data in a verified
  isolated non-production environment before testing participant visibility.
  Available memory was subsequently 186 MiB; heavy work remains stopped.
- User-provided schema metadata identifies non-default required columns for
  properties, market requests and offers to plan synthetic RLS fixtures.
  Constraint-compatible values, side-effecting triggers and an isolated
  database still need verification before those fixtures can be used.
- User-provided metadata confirms the current participant RPC is SECURITY
  DEFINER, its owner can SELECT both request and offer tables, and that owner
  is exempt from their RLS. Its own authentication and offer checks therefore
  govern the shown path. The pending RPC narrows completed requests to the
  selected offer; test that change and direct participant RLS in isolation.
  Available memory was 239 MiB; no database test or migration was run.
- User-provided deployed participant RPC definition checks for authentication,
  then permits the requester or an account with any offer on the request; it
  does not check completion or selected offer. The pending migration changes
  this rule for completed requests. The effective definer/table RLS context,
  caller behavior and impact must be checked before interpreting the change
  as either safe or vulnerable.
- User-provided deployed policy-helper definitions show public property
  eligibility excludes status sold; the marketing helper requires a qualifying
  marketing relationship. A sold property's buyer who is neither owner nor a
  qualifying marketer therefore has no shown permissive SELECT policy. The
  planned restrictive participant policy cannot grant that access. The
  selected offerer similarly lacks a shown direct SELECT policy for completed
  requests, although some client paths use the participant RPC. Design and
  verify the fix in isolation before applying the pending migration.
- Rechecked local test prerequisites: available memory was 284 MiB, Docker
  and psql are unavailable, and the configured supabase/seed.sql is absent.
  No isolated database, migration test, backup verification or production
  change was performed. Next restore at least 500 MB free memory, establish a
  verified non-production environment with jobs and external services isolated,
  verify a restorable backup, and test the participant RLS and pending
  migrations before requesting separate production approval.
- User-provided properties and market-request policies show RLS enabled. The
  proposed completed-request restrictive policy cannot itself grant SELECT;
  the shown permissive policies do not generally grant a selected non-owner
  offerer access to a completed request. Some application paths use the
  participant RPC, but end-to-end visibility is unverified. Likewise, buyer
  property access depends on existing permissive policies. Test both parties
  and outsiders before applying 20261225100000. No database changes were made.
  Available memory was 190 MiB, so heavy work remains stopped.
- User-provided withdrawal metadata reports the three backfill columns NOT
  NULL and an 8192-byte main table with unknown row estimate. Together with
  the validated foreign key and unique constraint, this addresses those
  specific null, reference and duplicate-key assumptions; data behavior and
  all other migration effects remain untested.
- User-provided backfill metadata shows validated auth.users foreign keys on
  all three source user-ID columns, plus a validated unique withdrawal
  (user_id, market_request_id) constraint. Estimates are 11 reservations,
  14 offers and unknown (-1) withdrawals; these are not exact row counts.
  Nullability and other backfill assumptions remain unverified.
- User-provided cron function extraction found candidates for all 11 active
  jobs, including campaign dispatch, viewing reminders and subscription
  expiry. Local historical migrations show campaign and reminder side effects
  and schedule jobs; deployed function equivalence and indirect external
  integrations remain unverified. Do not provision a branch that can run
  copied services/jobs against live resources. Available memory was 274 MiB.
- User-provided cron aggregation reports 11 active jobs, including two whose
  command text matches notification-related keywords; no commands matched the
  narrow payment/renewal or network keywords. Classifications can miss
  indirect calls and are not proof of isolation. No job was changed or run.
- User-provided isolation preflight reports pg_cron, cron.job and pg_net
  present; supabase_functions.hooks absent and no enabled trigger matches the
  narrow network-trigger metadata filter. This does not exclude wrapper
  functions, scheduled network calls or external integrations; actual
  non-production isolation remains unverified.
- User-provided 20261223010000 metadata reports the version unrecorded,
  supabase_realtime present without all-table publication, and public.ads not
  published. The ads table has RLS enabled, default replica identity, and
  anon/authenticated table-level SELECT. Realtime delivery and policy effects
  have not been tested; no publication change was made.
- User-provided real_estate_tax_settings metadata shows the expected columns,
  defaults, nullability and three validated constraints, with RLS enabled and
  no policies. Anon has no listed table privileges, while authenticated has
  all listed table privileges including TRUNCATE; RLS does not govern TRUNCATE.
  Accessible SQL paths, complete grants and isolated tax behavior remain
  unverified. Available memory was 289 MiB; do not start heavy work.
- User-provided 20261225100000 preflight reports its version, choices table,
  new policies and triggers absent, with all checked columns present. The
  existing participant-request RPC would be replaced and currently has
  anon/authenticated EXECUTE. Backfill integrity, RLS effects, other
  dependencies and behavior remain unverified; no migration was applied.
- User-provided 20261225090000 preflight reports the migration, review table
  and four named indexes absent, with seven checked dependency tables and the
  checked index columns present. The existing status-setting RPC would be
  replaced and currently has anon/authenticated EXECUTE. Its behavior and all
  dependencies remain unverified; isolated subscription and role tests remain
  required before any application.
- User-provided staff-policy inspection reports RLS enabled on both staff
  tables, not forced, with only authenticated SELECT policies. Direct row
  writes by ordinary non-bypass roles are therefore subject to default-deny
  RLS, while the separately observed TRUNCATE grants are not governed by RLS.
  Accessible SQL/RPC paths and SECURITY DEFINER behavior remain unverified.
- User-provided 20261225080000 preflight reports the migration and owner
  guard trigger absent, with required staff columns present. Both anon and
  authenticated have effective table-level INSERT, UPDATE, DELETE and
  TRUNCATE on platform_staff and its audit log; the staff grant, revoke and
  audit functions are executable by both roles. RLS does not govern TRUNCATE,
  but SQL access paths and policy behavior are not established by these grants.
  Inspect RLS policies and exposure before proposing any authorization change;
  no production SQL or role test was run.
- User-provided 20261225070000 preflight reports the version, development
  payment table, three new functions and reset triggers absent; runtime config,
  Realtime and checked dependency columns exist. Both auth-config helpers and
  the audit helper exist with anon/authenticated EXECUTE. Revocation impacts
  and non-production isolation have not been tested; no payment was run.
- User-provided direct comparison confirms the deployed public tax snapshot
  body matches the local file after CRLF and outer-whitespace normalization.
  All six checked bodies now match under the relevant normalization, but
  table definition, complete grants, dependencies and tax behavior remain
  unverified. The migration remains unrecorded; no history repair was made.
- User reports the pasted expected snapshot body matches the deployed body
  after normalizing line endings and outer whitespace, but its untrimmed hash
  does not match the local file hash. A locally computed checksum with the
  same trimming is needed to verify the actual file comparison.
- User-provided line comparison of the public tax snapshot shows CR characters
  at the ends of the pasted expected lines but not the database lines; the prior
  comparison normalized only the database side, so its false result is
  inconclusive. Normalize both sides and verify the pasted expected body against
  the local file checksum before considering reconciliation.
- User supplied the deployed public real-estate tax snapshot definition. Its
  displayed SQL appears to match the local statement, despite the prior body
  checksum mismatch; line endings and surrounding whitespace need comparison.
  Displayed similarity is not proof of byte-for-byte or behavioral equivalence.
- User-provided 20261225060000 comparison reports its version unrecorded, the
  tax settings table and RLS present, both listing triggers enabled, and five
  of six function bodies matching locally. The deployed public tax snapshot
  body differs; its exact definition and behavior remain unverified. Both
  internal checked functions are executable by anon; authorization needs
  review. Do not repair history or overwrite the differing function based on
  this inspection.
- User-provided 20261225050000 preflight reports its version, three new tables,
  ten of the eleven checked functions, and the VAT trigger absent. The billing
  table and checked input columns exist. The existing payment-intent function
  returns jsonb and is executable by anon and authenticated; the migration
  would replace it, so compare authorization and behavior in isolation before
  any change. The checklist's unresolved financial issues remain open.
- User-provided 20261223050000 preflight reports its version, proposals table
  and five notification functions absent. The staff permission helper,
  auth.uid() and checked staff columns exist. No notification delivery or
  role behavior was tested, and no migration was applied.
- User-provided 20261223040000 preflight reports its version, scheduling
  columns, constraint and relevant function signatures absent. The function
  it renames is also absent until 20261223030000 is applied, so ordering and
  isolated testing remain necessary; nothing was applied or repaired.
- User-provided 20261223030000 preflight reports its publication/review
  tables, index, four new RPCs and listed new policies absent; its two staff
  helpers exist and the legacy publish RPC returns jsonb. The migration is
  unrecorded. This is not a full dependency, data, authorization or behavioral
  test and does not authorize applying it to the linked project.
- User-provided targeted 20261223020000 audit shows its media table columns,
  defaults, constraints, bucket settings and five named policies correspond to
  the local definitions; the ad-management function body matches and the old
  publish RPC is unavailable to anon/authenticated. The version is still not
  recorded. Remaining grants, dependencies and behavior need isolated checks;
  do not infer that migration-history repair is safe from this comparison.
- User-provided targeted comparison shows both 20261219070000 session RPC
  bodies match the local file after CRLF normalization, with expected
  signatures, defaults, definer configuration and anonymous/authenticated
  EXECUTE results. Versions 20261219070000 and 20261219073000 remain
  unrecorded; dependency behavior has not been tested or history repaired.
- User-provided targeted comparison for 20261219061500 reported the function
  body exactly matches the local file after CRLF normalization, with expected
  security-definer, language, search path, service-role and client grants.
  The migration version remains unrecorded. This does not verify dependencies,
  scheduled execution or behavior, and no history repair was performed.
- Further ordering review: 20261223040000 renames the exact
  `platform_staff_save_ad_media` signature created by 20261223030000, then
  adds an owner wrapper. Skipping or repairing either version without checking
  both definitions can break ad submission and approval. No test branch is
  available; memory was 181 MiB and Docker/psql are unavailable.
- Further read-only review found historical migrations that schedule campaign,
  subscription-expiry and viewing-reminder jobs. `supabase/config.toml` enables
  seeding and points to `supabase/seed.sql`, which is not present locally.
  Supabase documents copied Edge Functions and enabled database webhooks for
  new branches. Confirm job, webhook and gateway isolation before provisioning;
  no automatic migration or test was run. Available memory was 199 MiB.
- User agreed to trying a separate empty test database despite possible
  charges. No branch was created: available memory was 237 MiB and Supabase
  documents that branches deploy the base project's Edge Functions and enable
  database webhooks. Before provisioning or testing, verify that scheduled
  jobs, webhooks, notifications and payments cannot reach live services.
  Production changes still require verified results and separate approval.
- User supplied the result of the metadata audit. All 16 versions remain
  unrecorded in that result. The ad-media table, its public-read policy,
  storage policies and private bucket exist, so rerunning
  20261223020000 as-is would conflict; later ad review tables are absent.
  The real-estate tax table and its two listing triggers exist despite its
  version being unrecorded. Their existence and hashes do not establish full
  equivalence with the local migration.
- The result shows VAT foundation, period-claim, development-payment,
  staff-subscription-review and deal-home-choice tables absent. The ad
  realtime publication does not include ads. Several internal security
  definer functions show anon EXECUTE grants, which require authorization
  review; table grants alone do not prove an RLS bypass. The user supplied
  audit output is not independent proof of target identity.
- The audit query executed successfully according to the supplied result.
  No migration, history repair or database write was executed by the agent.
  Available memory was 188 MiB and no isolated test environment was found.
- Added `supabase/sql/20261225_pending_migrations_read_only_audit.sql` for
  read-only inspection of the 16 pending versions and related metadata.
  Lightweight checks confirmed that all 16 referenced files exist and that
  the script has one read-only statement with balanced parentheses. The user
  subsequently supplied its results; hashes and object existence alone do not
  prove equivalence or replace isolated behavioral tests.
- Read-only Supabase migration list and linked dry run both identify 16 local
  migration versions not recorded remotely, from 20261219034000 through
  20261225100000. A table-stat inspection shows that
  public.real_estate_tax_settings exists; this is not proof its definition
  matches the unrecorded migration. Earlier manual application was reported.
- The pending files include billing and VAT triggers, staff permissions and
  subscription changes, and restrictive listing policies. Applying them all
  or marking them applied without a schema and behavior comparison is unsafe.
- The account lists one linked project and no preview branches. Docker and
  psql are unavailable; available memory was 315 MiB. No database changes,
  history repairs, tests, production deployments, or payments were executed.
  Next obtain an isolated non-production database and a restorable backup,
  reconcile definitions and history, then test the pending migrations and
  rollback scripts before seeking separate approval for production.

## 2026-12-25 | Shorts reports and migration history

- Replaced the Shorts report success placeholder with existing property and
  market-request report forms. A market-request insertion failure now reaches
  the form instead of being silently reported as success; property RPC results
  must be maps. The market-request report table is not defined in the local
  migration files and its deployed availability and permissions are unverified.
- Added photo download with a stamped JPEG; failed decoding cannot return the
  unmarked source. Video download with a moving watermark is not implemented.
  Added two export tests, not run because available memory fell to 201 MiB.
  The editor Problems tool reported no errors in the changed Dart files or test.
  Runtime, device downloads and report submission have not been tested.
- Publisher names and avatars are no longer fetched or shown when the
  corresponding public-name flag is disabled; cached profile fetches now
  trigger a repaint. Validate publisher identity and consent on staging.
- A read-only linked migration list succeeded and listed 16 local versions
  missing from remote migration history. This does not establish whether their
  SQL has already been executed manually; notably 20261225060000 was reported
  previously as manually applied. The linked environment is not verified as
  non-production. No migrations were applied; Docker is unavailable. Reconcile
  schema and history and test on isolated staging before any deployment.
- The previous Shorts completion summary overstated the implementation:
  moving-watermark video export and several playback and identity interactions
  remain unverified. Do not treat the feature or a release build as complete.

## 2026-12-25 | Shorts diagnostic cleanup

- Added braces to the six reported conditionals in home_shorts_feed_page.dart.
  The editor Problems tool reported no errors in that file and git diff
  --check passed. Available memory was 267 MiB; a fresh analyzer run and
  Flutter build were deferred.
- Migration history and target environment remain unverified. Next reconcile
  the target against a verified non-production database and test there before
  seeking separate production approval. No SQL or deployment was performed.

## 2026-12-25 | Shorts quick-browse controls

- Added persistent playback-speed preference, contextual three-dot options,
  auto-advance toggle, hold-to-speed gestures, middle-area playback toggle,
  and side-only details actions in the quick-browse feed.
- Added live deduplication and ended/deleted listing/request filtering,
  moving platform/photographer media watermarks, publisher identity rows,
  full-screen publisher image/profile sheets, and automatic media-slide
  advancement when enabled.
- Verified Dart formatting and targeted analyzer checks: no errors in the four
  modified Shorts/preference/player/watermark files. Full Flutter build,
  device interaction, native video, Supabase profiles, and database behavior
  remain unverified. No migration or payment/database change was executed.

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
