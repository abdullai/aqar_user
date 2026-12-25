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
