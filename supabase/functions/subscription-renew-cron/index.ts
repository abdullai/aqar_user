// deno-lint-ignore-file no-explicit-any
// Scheduled auto-renew (Supabase Dashboard → Edge Functions → Schedules, or external cron):
//   POST https://<project>.supabase.co/functions/v1/subscription-renew-cron
//   Header: x-subscription-cron-secret: <SUBSCRIPTION_CRON_SECRET>
//
// Secrets (same project as moyasar-webhook):
//   SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY
//   MOYASAR_SECRET_KEY, MOYASAR_CALLBACK_URL  (callback required for token payments)
//   SUBSCRIPTION_CRON_SECRET                  (required — do not expose publicly)
//
// Flow: picks active subscriptions with auto_renew whose ends_at is within a renewal window,
// skips if a recent pending billing exists, loads default saved_cards token, creates
// billing_transactions (pending), POSTs Moyasar /v1/payments with metadata.purpose=auto_renew.
// If Moyasar returns paid immediately, marks billing success; webhook + webhook helper extend
// the subscription when purpose=auto_renew. If initiated (3DS), leaves pending for webhook.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import { renewablePeriod } from "./renewal_period.ts";

function moyasarApiBase(_secretKey: string): string {
  return "https://api.moyasar.com/v1";
}

function json(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

function basicAuthHeader(secretKey: string): string {
  const raw = `${secretKey}:`;
  const bin = new TextEncoder().encode(raw);
  let s = "";
  for (const b of bin) s += String.fromCharCode(b);
  return `Basic ${btoa(s)}`;
}

function halalasFromSar(amount: number): number {
  return Math.round(amount * 100);
}

function merchantContact(): string {
  return (Deno.env.get("MOYASAR_METADATA_MERCHANT_CONTACT") ?? "").trim() ||
    "Abdullah Issa Ahmed Abuhia";
}

async function notifyAutoRenewFailed(
  svc: ReturnType<typeof createClient>,
  userId: string,
  subscriptionId: string,
  billingId: string | null,
  reason: string,
): Promise<void> {
  await svc.rpc("notify_subscription_auto_renew_failed", {
    p_user_id: userId,
    p_subscription_id: subscriptionId,
    p_billing_transaction_id: billingId,
    p_reason: reason,
  }).catch(() => null);
}

async function lastUsedSavedCard(
  svc: ReturnType<typeof createClient>,
  userId: string,
): Promise<{ id: string; card_token: string } | null> {
  const { data: lastBill } = await svc
    .from("billing_transactions")
    .select("card_id")
    .eq("user_id", userId)
    .eq("status", "success")
    .not("card_id", "is", null)
    .order("completed_at", { ascending: false })
    .limit(1)
    .maybeSingle();
  const lastId = String((lastBill as Record<string, unknown> | null)?.card_id ?? "")
    .trim();
  if (lastId) {
    const { data: named } = await svc
      .from("saved_cards")
      .select("id,card_token")
      .eq("id", lastId)
      .eq("user_id", userId)
      .maybeSingle();
    const token = String((named as Record<string, unknown> | null)?.card_token ?? "")
      .trim();
    if (named && token) {
      return { id: String((named as Record<string, unknown>).id), card_token: token };
    }
  }
  const { data: cards } = await svc
    .from("saved_cards")
    .select("id,card_token")
    .eq("user_id", userId)
    .order("is_default", { ascending: false })
    .order("created_at", { ascending: false })
    .limit(1);
  const row = (cards ?? [])[0] as Record<string, unknown> | undefined;
  const token = String(row?.card_token ?? "").trim();
  const id = String(row?.id ?? "").trim();
  if (!id || !token) return null;
  return { id, card_token: token };
}

async function configuredAutoPayCard(
  svc: ReturnType<typeof createClient>,
  userId: string,
  subscriptionId: string,
): Promise<{ id: string; card_token: string } | null> {
  const { data: sub } = await svc
    .from("user_subscriptions")
    .select("auto_pay_card_id")
    .eq("id", subscriptionId)
    .eq("user_id", userId)
    .maybeSingle();
  const cardId = String((sub as Record<string, unknown> | null)?.auto_pay_card_id ?? "").trim();
  if (!cardId) return null;
  const { data: card } = await svc
    .from("saved_cards")
    .select("id,card_token")
    .eq("id", cardId)
    .eq("user_id", userId)
    .maybeSingle();
  const token = String((card as Record<string, unknown> | null)?.card_token ?? "").trim();
  return card && token ? { id: cardId, card_token: token } : null;
}

async function hasRecentPendingBilling(
  svc: ReturnType<typeof createClient>,
  subscriptionId: string,
): Promise<boolean> {
  const since = new Date(Date.now() - 2 * 3600 * 1000).toISOString();
  const { data, error } = await svc
    .from("billing_transactions")
    .select("id")
    .eq("subscription_id", subscriptionId)
    .eq("status", "pending")
    .gte("created_at", since)
    .limit(1);
  if (error) return true;
  return (data?.length ?? 0) > 0;
}

serve(async (req) => {
  if (req.method !== "POST" && req.method !== "GET") {
    return json(405, { error: "method_not_allowed" });
  }

  const expected = (Deno.env.get("SUBSCRIPTION_CRON_SECRET") ?? "").trim();
  const hdr = (req.headers.get("x-subscription-cron-secret") ?? "").trim();
  if (!expected || hdr !== expected) {
    return json(401, { error: "invalid_cron_secret" });
  }

  const supabaseUrl = (Deno.env.get("SUPABASE_URL") ?? "").trim();
  const serviceKey = (Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "").trim();
  const moyasarSecret = (Deno.env.get("MOYASAR_SECRET_KEY") ?? "").trim();
  const callbackUrl = (Deno.env.get("MOYASAR_CALLBACK_URL") ?? "").trim();

  if (!supabaseUrl || !serviceKey) {
    return json(500, { error: "supabase_misconfigured" });
  }
  if (!moyasarSecret || !callbackUrl) {
    return json(200, {
      ok: true,
      skipped: true,
      reason: "moyasar_secret_or_callback_missing",
    });
  }

  const svc = createClient(supabaseUrl, serviceKey);
  const now = new Date();
  const dueAt = now.toISOString();
  const past = new Date(now.getTime() - 14 * 24 * 3600 * 1000).toISOString();

  const { data: subs, error: qErr } = await svc
    .from("user_subscriptions")
    .select("id,user_id,plan_id,period,is_lifetime,ends_at,status,auto_renew")
    .eq("auto_renew", true)
    .eq("status", "active")
    .lte("ends_at", dueAt)
    .gt("ends_at", past)
    .limit(20);

  if (qErr) {
    return json(500, { error: "query_failed", detail: qErr.message });
  }

  const results: Record<string, unknown>[] = [];

  for (const raw of subs ?? []) {
    const s = raw as Record<string, unknown>;
    const subId = String(s.id ?? "").trim();
    const userId = String(s.user_id ?? "").trim();
    const planId = String(s.plan_id ?? "").trim();
    const period = renewablePeriod(s.period, s.is_lifetime);
    if (!subId || !userId || !planId) {
      results.push({ subscription_id: subId, skipped: "bad_row" });
      continue;
    }
    if (!period) {
      results.push({ subscription_id: subId, skipped: "non_renewable_period" });
      continue;
    }

    const periodStart = String(s.ends_at ?? "").trim();
    if (!periodStart) {
      results.push({ subscription_id: subId, skipped: "missing_due_date" });
      continue;
    }
    const periodStartDate = new Date(periodStart);
    if (!Number.isFinite(periodStartDate.getTime())) {
      results.push({ subscription_id: subId, skipped: "invalid_due_date" });
      continue;
    }
    const periodEndDate = period === "yearly"
      ? new Date(Date.UTC(periodStartDate.getUTCFullYear() + 1, periodStartDate.getUTCMonth(), periodStartDate.getUTCDate(), periodStartDate.getUTCHours(), periodStartDate.getUTCMinutes(), periodStartDate.getUTCSeconds()))
      : new Date(Date.UTC(periodStartDate.getUTCFullYear(), periodStartDate.getUTCMonth() + 1, periodStartDate.getUTCDate(), periodStartDate.getUTCHours(), periodStartDate.getUTCMinutes(), periodStartDate.getUTCSeconds()));
    const { data: claim } = await svc.rpc("claim_subscription_renewal_period", {
      p_subscription_id: subId,
      p_period_start: periodStartDate.toISOString(),
      p_period_end: periodEndDate.toISOString(),
    });
    if (!claim || claim.ok !== true || claim.claimed !== true) {
      results.push({ subscription_id: subId, skipped: "period_claimed" });
      continue;
    }

    const { data: planRow, error: pErr } = await svc
      .from("subscription_plans")
      .select("price_monthly,price_yearly")
      .eq("id", planId)
      .maybeSingle();
    if (pErr || !planRow) {
      results.push({ subscription_id: subId, error: "plan_fetch" });
      continue;
    }
    const plan = planRow as Record<string, unknown>;

    if (await hasRecentPendingBilling(svc, subId)) {
      results.push({ subscription_id: subId, skipped: "pending_billing_recent" });
      continue;
    }

    const card = await configuredAutoPayCard(svc, userId, subId) ??
      await lastUsedSavedCard(svc, userId);
    if (!card) {
      await svc.from("user_subscriptions").update({
        auto_renew_last_failure_at: new Date().toISOString(),
        auto_renew_last_failure_reason: "no_saved_card",
      }).eq("id", subId);
      await notifyAutoRenewFailed(svc, userId, subId, null, "no_saved_card");
      results.push({ subscription_id: subId, error: "no_saved_card" });
      continue;
    }

    const cardId = card.id;
    const token = card.card_token;

    let amountSar = period === "yearly"
      ? (typeof plan.price_yearly === "number"
        ? plan.price_yearly
        : Number.parseFloat(String(plan.price_yearly ?? "0")))
      : (typeof plan.price_monthly === "number"
        ? plan.price_monthly
        : Number.parseFloat(String(plan.price_monthly ?? "0")));
    const { data: quote } = await svc.rpc("compute_canonical_charge", {
      p_plan_id: planId,
      p_period: period,
      p_with_auto_pay: true,
    });
    const q = quote as Record<string, unknown> | null;
    if (q && q.ok === true) {
      const billed = Number(q.final_amount ?? q.price_after_auto_pay ?? 0);
      if (Number.isFinite(billed) && billed > 0) amountSar = billed;
    }
    if (!Number.isFinite(amountSar) || amountSar <= 0) {
      results.push({ subscription_id: subId, error: "bad_plan_price" });
      continue;
    }

    const { data: ins, error: insErr } = await svc.from("billing_transactions").insert({
      user_id: userId,
      subscription_id: subId,
      amount: amountSar,
      currency: "SAR",
      status: "pending",
      payment_method: "card_auto_renew",
      card_id: cardId,
      purpose: "auto_renew",
      plan_id: planId,
      billing_period: period,
      title_ar: "تجديد اشتراك تلقائي",
      title_en: "Subscription auto-renewal",
      gateway_response: {
        pending_gateway: "moyasar",
        cron: "subscription-renew-cron",
        purpose: "auto_renew",
      },
    }).select("id").single();

    if (insErr || !ins?.id) {
      results.push({ subscription_id: subId, error: insErr?.message ?? "insert_failed" });
      continue;
    }

    const billingId = String(ins.id).trim();
    const meta = {
      billing_transaction_id: billingId,
      user_id: userId,
      purpose: "auto_renew",
      merchant_contact: merchantContact(),
      product: "aqar_reliable",
    };

    const body = {
      given_id: billingId,
      amount: halalasFromSar(amountSar),
      currency: "SAR",
      description: "Aqar subscription auto-renewal",
      callback_url: callbackUrl,
      metadata: meta,
      source: {
        type: "token",
        token,
        "3ds": true,
        manual: false,
      },
    };

    let payJson: any = null;
    try {
      const payRes = await fetch(`${moyasarApiBase(moyasarSecret)}/payments`, {
        method: "POST",
        headers: {
          Authorization: basicAuthHeader(moyasarSecret),
          "Content-Type": "application/json",
        },
        body: JSON.stringify(body),
      });
      payJson = await payRes.json().catch(() => null);
      if (!payRes.ok) {
        await svc.from("billing_transactions").update({
          status: "failed",
          gateway_response: { moyasar_http_error: payRes.status, body: payJson },
          completed_at: new Date().toISOString(),
        }).eq("id", billingId).eq("status", "pending");
        await svc.from("user_subscriptions").update({
          auto_renew_last_failure_at: new Date().toISOString(),
          auto_renew_last_failure_reason: `moyasar_http_${payRes.status}`,
        }).eq("id", subId);
        await notifyAutoRenewFailed(
          svc,
          userId,
          subId,
          billingId,
          "insufficient_funds",
        );
        results.push({ subscription_id: subId, billing_id: billingId, error: "moyasar_http", status: payRes.status });
        continue;
      }
    } catch (e) {
      await svc.from("billing_transactions").update({
        gateway_response: {
          network_error: "gateway_response_unknown",
          network_error_detail: String(e).slice(0, 500),
          requires_gateway_reconciliation: true,
        },
      }).eq("id", billingId).eq("status", "pending");
      await svc.from("user_subscriptions").update({
        auto_renew_last_failure_at: new Date().toISOString(),
        auto_renew_last_failure_reason: "moyasar_response_unknown",
      }).eq("id", subId);
      await notifyAutoRenewFailed(svc, userId, subId, billingId, "network");
      results.push({ subscription_id: subId, billing_id: billingId, error: "network" });
      continue;
    }

    const st = String(payJson?.status ?? "").toLowerCase();
    const payId = payJson?.id != null ? String(payJson.id).trim() : "";

    if (st === "paid" || st === "captured") {
      await svc.rpc("mark_billing_gateway_outcome", {
        p_billing_transaction_id: billingId,
        p_status: "success",
        p_gateway_transaction_id: payId,
        p_gateway_response: payJson,
      });
      const { error: rpcErr } = await svc.rpc("fulfill_paid_billing", {
        p_billing_transaction_id: billingId,
      });
      if (rpcErr) {
        results.push({
          subscription_id: subId,
          billing_id: billingId,
          moyasar_status: st,
          rpc_error: rpcErr.message,
        });
      } else {
        results.push({ subscription_id: subId, billing_id: billingId, moyasar_status: st, pay_id: payId });
      }
    } else if (st === "failed" || st === "voided") {
      await svc.from("billing_transactions").update({
        status: "failed",
        gateway_transaction_id: payId || null,
        gateway_response: payJson,
        completed_at: new Date().toISOString(),
      }).eq("id", billingId).eq("status", "pending");
      await svc.from("user_subscriptions").update({
        auto_renew_last_failure_at: new Date().toISOString(),
        auto_renew_last_failure_reason: st,
      }).eq("id", subId);
      await notifyAutoRenewFailed(svc, userId, subId, billingId, "insufficient_funds");
      results.push({ subscription_id: subId, billing_id: billingId, moyasar_status: st });
    } else {
      // initiated / pending 3DS — leave billing pending; webhook finalizes
      await svc.from("billing_transactions").update({
        gateway_transaction_id: payId || null,
        gateway_response: payJson,
      }).eq("id", billingId).eq("status", "pending");
      results.push({ subscription_id: subId, billing_id: billingId, moyasar_status: st, note: "awaiting_webhook" });
    }
  }

  return json(200, { ok: true, count: results.length, results });
});
