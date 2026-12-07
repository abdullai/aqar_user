import { serve } from "https://deno.land/std@0.224.0/http/server.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json; charset=utf-8",
};

type FalPayload = {
  valid: boolean;
  status: string;
  broker_name: string | null;
  email: string | null;
  mobile: string | null;
  city: string | null;
  district: string | null;
  region: string | null;
  license_type: string | null;
  license_no: string;
  license_status_text: string | null;
  end_date: string | null;
  source: string;
  error?: string;
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: corsHeaders,
  });
}

function parseEndDateIso(text: string): string | null {
  const match = text.match(
    /(?:تاريخ الانتهاء|انتهاء الرخصة|تاريخ نهاية الرخصة|valid until|expiry date|expires)[^\d]{0,80}(20\d{2})[/-](\d{2})[/-](\d{2})/i,
  );
  return match ? `${match[1]}-${match[2]}-${match[3]}` : null;
}

function isEndDateActive(iso: string): boolean {
  const end = new Date(iso + "T23:59:59.999Z");
  return end.getTime() >= Date.now();
}

function heuristicFromHtml(html: string, licenseNo: string): FalPayload {
  const text = html.replace(/<[^>]*>/g, " ").replace(/\s+/g, " ");
  const end = parseEndDateIso(text);
  const statusText = text.match(
    /(?:حالة الرخصة|حالة الترخيص|الحالة|status)\s*[:：]?\s*(سارية|ساري|نشط|منتهية|منتهي|ملغاة|ملغي|موقوفة|موقوف|active|expired|inactive)/i,
  )?.[1] ?? (/سارية\s+حتى/i.test(text) ? "سارية" : null);
  const inactive = statusText != null &&
    /منتهية|منتهي|ملغاة|ملغي|موقوفة|موقوف|expired|inactive/i.test(statusText);
  const licenseFound = text.includes(licenseNo);
  const expired = inactive || (end != null && !isEndDateActive(end));
  const verified = licenseFound && end != null && statusText != null;
  return {
    valid: verified && !expired,
    status: expired
      ? "expired"
      : verified
      ? "active"
      : "parse_incomplete",
    broker_name: null,
    email: null,
    mobile: null,
    city: null,
    district: null,
    region: null,
    license_type: null,
    license_no: licenseNo,
    license_status_text: end ? `سارية حتى تاريخ ${end.replaceAll("-", "/")}` : null,
    end_date: end,
    source: "rega_html_heuristic",
    error: verified ? undefined : "verification_incomplete",
  };
}

async function tryFetchRega(licenseNo: string): Promise<string | null> {
  const url = `https://aqari.rega.gov.sa/Inquires/Brokerage/Details/${licenseNo}`;
  // مهلة قصوى 6 ثوانٍ — يكفي لاستجابة سريعة دون حبس المستخدم.
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 6000);
  try {
    const res = await fetch(url, {
      signal: controller.signal,
      headers: {
        "User-Agent":
          "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36",
        Accept: "text/html,application/xhtml+xml;q=0.9,*/*;q=0.8",
        "Accept-Language": "ar-SA,ar;q=0.9,en-US;q=0.8,en;q=0.7",
      },
    });
    if (!res.ok) return null;
    return await res.text();
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

serve(async (req) => {
  try {
    if (req.method === "OPTIONS") {
      return new Response("ok", { headers: corsHeaders });
    }

    if (req.method !== "POST") {
      return json({ error: "Method not allowed" }, 405);
    }

    const body = await req.json().catch(() => ({}));
    const licenseNo = String(body?.license_no ?? "").replace(/\D/g, "");

    if (!/^\d{10}$/.test(licenseNo)) {
      return json({
        valid: false,
        status: "invalid_license_no",
        broker_name: null,
        email: null,
        mobile: null,
        city: null,
        district: null,
        region: null,
        license_type: null,
        license_no: licenseNo,
        license_status_text: null,
        end_date: null,
        source: "none",
      } satisfies FalPayload);
    }

    const html = await tryFetchRega(licenseNo);
    if (html && html.length > 200) {
      let out = heuristicFromHtml(html, licenseNo);
      if (out.end_date && !isEndDateActive(out.end_date)) {
        out = { ...out, valid: false, status: "expired" };
      }
      return json(out);
    }

    return json({
      valid: false,
      status: "rega_unreachable",
      broker_name: null,
      email: null,
      mobile: null,
      city: null,
      district: null,
      region: null,
      license_type: null,
      license_no: licenseNo,
      license_status_text: null,
      end_date: null,
      source: "none",
      error:
        "تعذر الاتصال ببوابة REGA أو الرفض من الخادم. تحقق من الرقم أو حاول لاحقاً.",
    } satisfies FalPayload);
  } catch {
    return json(
      {
        valid: false,
        error: "تعذر التحقق من رخصة فال حالياً.",
        status: "server_error",
        broker_name: null,
        email: null,
        mobile: null,
        city: null,
        district: null,
        region: null,
        license_type: null,
        license_no: "",
        license_status_text: null,
        end_date: null,
        source: "error",
      } satisfies FalPayload,
      500,
    );
  }
});
