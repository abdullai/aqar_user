# Platform notification proposals (review only)

This is independent of login ads. The standalone
`PlatformNotificationProposalsScreen(lang: ...)` and migration
`20261223050000` implement review-only proposals. The staff desk has a
separate review-only entry, visible only when the server verifies submission
or review permissions. The migration must be applied before it can appear.
Active owners or `can_ads` staff may submit; active owners/deputies (`can_grant`)
may review, but not their own proposal. The proposal snapshot, submitter,
reviewer, timestamps and decision remain in a separate table accessible only
through checked RPCs. It cannot be edited or deleted by app clients. Both
languages, audience, channel(s), and a future intended Riyadh civil time are
required. The recorded time is not a job or delivery promise.
The proposal list displays the content matching the current UI language;
reviewers must switch UI language to inspect the other translation.

## Why delivery is disabled

* The bell inbox and realtime hub consume `in_app_notifications`, keyed by
  `user_id` or a platform broadcast. Existing SQL
  `supabase/sql/20260429_market_request_push_outbox.sql` installs an
  insert-triggered push outbox for user notifications, while the
  `send_push` edge function also supports an in-app notification webhook.
  Their deployment/configuration and a bell-only bypass are not verified.
* `send_push` resolves `user_push_tokens` and calls FCM; its result count is
  attempts, not confirmed deliveries. No campaign-specific consent,
  audience resolver, isolated delivery channel, durable campaign worker or
  verified receipt/retry handling was found. A token alone is not marketing
  consent. Mobile permissions and local alert settings exist, but do not
  establish server-side campaign opt-in. Web FCM is disabled in
  `NotificationService`.
* Therefore neither approval nor expiry of a timer inserts a notification,
  enqueues push, calls an edge function, or sends anything. Existing
  notifications and preferences are untouched.
* Separately, opening the existing staff desk calls
  `platform_staff_run_due_campaigns`; its legacy SQL can dispatch due
  `ops_push_campaigns` and purge expired campaign inbox rows. That migration
  also attempts to configure a cron job. Deployment and configuration are
  unverified. The new proposals are in a different table and are not processed
  by that legacy code, but entering the desk is not necessarily side-effect
  free for existing campaigns. This change does not alter that legacy behavior.

Before delivery can be implemented, verify deployed triggers/webhooks and
worker, establish per-channel opt-in and audience eligibility, isolate bell
from device push, enforce permissions and opt-outs at send time, add an
idempotent auditable delivery/receipt workflow, and test it without live sends.
