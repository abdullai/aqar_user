import { strict as assert } from "node:assert";
import { test } from "node:test";
import { matchesRenewalPayment, renewablePeriod, renewalEnd, renewalPrice } from "./renewal_period.ts";

test("month-end and leap-year renewals retain UTC time", () => {
  const start = new Date("2024-01-31T23:59:59.789Z");
  const feb = renewalEnd(start, "monthly");
  assert.equal(feb.toISOString(), "2024-02-29T23:59:59.789Z");
  assert.equal(renewalEnd(feb, "yearly").toISOString(), "2025-02-28T23:59:59.789Z");
  assert.equal(start.getUTCDate(), 31);
});

test("reject mismatched renewal receipts before fulfillment", () => {
  const expected = { billingId: "b", userId: "u", halalas: 1250, live: false };
  const metadata = { billing_transaction_id: "b", user_id: "u", purpose: "auto_renew" };
  const receipt = { id: "p", currency: "SAR", amount: 1250, livemode: false, metadata };
  assert.equal(matchesRenewalPayment(receipt, expected), true);
  for (const patch of [
    { id: "" }, { amount: 1251 }, { currency: "USD" }, { livemode: true },
    { livemode: undefined }, { metadata: null }, { metadata: { ...metadata, user_id: "x" } },
    { metadata: { ...metadata, billing_transaction_id: "x" } },
    { metadata: { ...metadata, purpose: "other" } },
  ]) {
    assert.equal(matchesRenewalPayment({ ...receipt, ...patch }, expected), false);
  }
});

test("only accept the requested plan and period with a valid final price", () => {
  const q = { ok: true, plan_id: "p", period: "monthly", final_amount: "19.50" };
  assert.equal(renewalPrice(q, "p", "monthly"), 19.5);
  assert.equal(renewalPrice(q, "other", "monthly"), null);
  assert.equal(renewalPrice(q, "p", "yearly"), null);
  assert.equal(renewalPrice({ ...q, ok: false }, "p", "monthly"), null);
  for (const final_amount of [0, -1, true, null, undefined, "bad", Infinity, 0.001]) {
    assert.equal(renewalPrice({ ...q, final_amount }, "p", "monthly"), null);
  }
});

test("monthly and yearly subscriptions can be renewed", () => {
  assert.equal(renewablePeriod("monthly", false), "monthly");
  assert.equal(renewablePeriod("yearly", false), "yearly");
});

test("one-time and lifetime subscriptions cannot be renewed", () => {
  assert.equal(renewablePeriod("one_time", false), null);
  assert.equal(renewablePeriod("monthly", true), null);
});

test("missing and unknown periods are not treated as monthly", () => {
  assert.equal(renewablePeriod(null, false), null);
  assert.equal(renewablePeriod("weekly", false), null);
});
