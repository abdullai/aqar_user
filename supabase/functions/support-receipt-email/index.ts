import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Content-Type": "application/json; charset=utf-8",
};

function maskEmail(email: string): string {
  const at = email.indexOf("@");
  if (at < 2) return "";
  return `${email.slice(0, 1)}•••@${email.slice(at + 1)}`;
}

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ status: "queued" }), { headers: cors });
  }

  const body = await req.json().catch(() => ({}));
  const ref = String(body?.public_ref ?? "").replace(/\D/g, "");
  if (!/^\d{10}$/.test(ref)) {
    return new Response(JSON.stringify({ status: "queued" }), { headers: cors });
  }

  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!url || !key) {
    return new Response(JSON.stringify({ status: "queued" }), { headers: cors });
  }

  const sb = createClient(url, key, { auth: { persistSession: false } });
  const { data, error } = await sb
    .from("support_receipt_outbox")
    .select("id, email, subject_line, status, attempt_count, public_ref")
    .eq("public_ref", ref)
    .maybeSingle();

  if (error || !data) {
    return new Response(JSON.stringify({ status: "queued" }), { headers: cors });
  }

  const email = String(data.email ?? "");
  const masked = maskEmail(email);
  if (data.status === "sent") {
    return new Response(
      JSON.stringify({ status: "already", masked }),
      { headers: cors },
    );
  }
  if (Number(data.attempt_count ?? 0) >= 5) {
    return new Response(
      JSON.stringify({ status: "queued", masked }),
      { headers: cors },
    );
  }

  const subject = `تذكرة دعم ${ref}`;
  const text = [
    "تذكرة الدعم الفني — موثوق لاين",
    `الرقم: ${ref}`,
    data.subject_line ? `الموضوع: ${data.subject_line}` : "",
    "احتفظ بهذا الرقم. المتابعة من أيقونة الدعم ثم رمز الجوال المرتبط بالتذكرة.",
    "الرقم وحده لا يفتح تذكرة شخص آخر.",
    "",
    "Support ticket — Mawthuq Line",
    `Number: ${ref}`,
    "Keep this number. Follow it from the support icon, then the mobile code linked to the ticket.",
    "The number alone does not open someone else's ticket.",
  ].filter(Boolean).join("\n");

  const resendKey = Deno.env.get("RESEND_API_KEY") ?? "";
  const from = Deno.env.get("SUPPORT_EMAIL_FROM") ??
    "Mawthuq Line <support@mawthuq-line.com>";
  let sent = false;

  if (resendKey) {
    const res = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${resendKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        from,
        to: [email],
        subject,
        text,
      }),
    });
    sent = res.ok;
  }

  await sb
    .from("support_receipt_outbox")
    .update({
      status: sent ? "sent" : "waiting_provider",
      attempt_count: Number(data.attempt_count ?? 0) + 1,
      sent_at: sent ? new Date().toISOString() : null,
    })
    .eq("id", data.id);

  return new Response(
    JSON.stringify({ status: sent ? "sent" : "queued", masked }),
    { headers: cors },
  );
});
