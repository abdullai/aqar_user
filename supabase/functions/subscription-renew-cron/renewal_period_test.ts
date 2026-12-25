import { strict as assert } from "node:assert";
import { test } from "node:test";
import { renewablePeriod } from "./renewal_period.ts";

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
