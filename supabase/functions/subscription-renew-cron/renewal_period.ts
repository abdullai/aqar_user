export function matchesRenewalPayment(
  payment: Record<string, unknown> | null,
  expected: { billingId: string; userId: string; halalas: number; live: boolean },
): boolean {
  if (!payment || typeof payment.id !== "string" || !payment.id.trim()) return false;
  const meta = payment.metadata as Record<string, unknown> | null;
  return meta?.billing_transaction_id === expected.billingId &&
    meta?.user_id === expected.userId && meta?.purpose === "auto_renew" &&
    payment.currency === "SAR" && Number.isSafeInteger(expected.halalas) &&
    expected.halalas > 0 && payment.amount === expected.halalas &&
    (payment.livemode === expected.live || payment.livemode === String(expected.live));
}

// Match PostgreSQL calendar intervals, including month-end and leap days.
export function renewalEnd(start: Date, period: "monthly" | "yearly"): Date {
  const end = new Date(start.getTime());
  end.setUTCMonth(end.getUTCMonth() + (period === "yearly" ? 12 : 1), 1);
  const last = new Date(end.getTime());
  last.setUTCMonth(last.getUTCMonth() + 1, 0);
  end.setUTCDate(Math.min(start.getUTCDate(), last.getUTCDate()));
  return end;
}

export function renewablePeriod(
  period: unknown,
  isLifetime: unknown,
): "monthly" | "yearly" | null {
  if (isLifetime === true || typeof period !== "string") return null;
  const normalized = period.trim();
  return normalized === "monthly" || normalized === "yearly"
    ? normalized
    : null;
}

export function renewalPrice(
  quote: Record<string, unknown> | null, planId: string, period: string,
): number | null {
  if (quote?.ok !== true || quote.plan_id !== planId || quote.period !== period) return null;
  const raw = quote.final_amount;
  if (typeof raw !== "number" && typeof raw !== "string") return null;
  if (!/^\d+(\.\d+)?$/.test(String(raw))) return null;
  const halalas = Math.round(Number(raw) * 100);
  return Number.isSafeInteger(halalas) && halalas > 0 ? halalas / 100 : null;
}
