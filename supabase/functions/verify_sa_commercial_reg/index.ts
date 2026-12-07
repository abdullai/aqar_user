import { serve } from "https://deno.land/std@0.224.0/http/server.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json; charset=utf-8",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: corsHeaders,
  });
}

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const body = await req.json().catch(() => ({}));
  const raw = String(body?.unified_reg_no ?? body?.cr_no ?? "").replace(/\D/g, "");

  if (raw.length !== 10) {
    return json({
      ok: false,
      error: "invalid_length",
      message: "Use the 10-digit unified commercial registration number.",
    });
  }

  const regNo = raw.slice(0, 10);

  try {
    const url =
      `https://mc.gov.sa/ar/eservices/Pages/Commercial-data.aspx?cr=${encodeURIComponent(regNo)}`;
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 6000);
    try {
      const res = await fetch(url, {
        signal: controller.signal,
        headers: {
          "User-Agent":
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36",
          "Accept-Language": "ar-SA,ar;q=0.9,en;q=0.8",
        },
      });
      if (!res.ok) {
        return json({
          ok: false,
          error: "mc_unreachable",
          message: "Could not reach MC portal.",
        });
      }

      const html = await res.text();
      const issue = html.match(/(20\d{2}-\d{2}-\d{2})/);
      const statusText = html.match(
        /(?:الحالة|حالة السجل التجاري|حالة السجل|status)[\s\S]{0,160}?(غير نشط|غير ساري|مشطوب|منتهي|ملغى|موقوف|نشط|ساري|active|inactive|expired)/i,
      )?.[1] ?? null;
      const inactiveStatus = statusText != null &&
        /مشطوب|منتهي|ملغى|موقوف|غير نشط|غير ساري|inactive|expired/i.test(statusText);
      const verifiedStatus = statusText != null;
      const registryFound = html.includes(regNo);
      return json({
        ok: issue != null && verifiedStatus && registryFound,
        valid_for_active: issue != null && verifiedStatus && registryFound &&
          !inactiveStatus,
        entity_name_ar: null,
        registry_status_ar: statusText,
        commercial_reg_no: regNo,
        issue_date: issue?.[1] ?? null,
        activity_end_ok: false,
        source: "mc_html_partial",
        error: issue != null && (!verifiedStatus || !registryFound)
          ? "verification_incomplete"
          : null,
      });
    } finally {
      clearTimeout(timer);
    }
  } catch {
    return json({ ok: false, error: "mc_unreachable" }, 500);
  }
});
