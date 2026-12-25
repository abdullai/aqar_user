// Offline test of the scheduled handler. No network or database bindings.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { stripTypeScriptTypes } = require('node:module');
const { readFileSync } = require('node:fs');
const { runInNewContext } = require('node:vm');
const root = '../supabase/functions/subscription-renew-cron/';
const source = readFileSync(require.resolve(root + 'index.ts'), 'utf8');
const handler = stripTypeScriptTypes(source.replace(/^import .*;$/gm, ''));
const helpers = require(root + 'renewal_period.ts');

async function simulate(overrides, change = {}) {
  const row = {
    id: 'sub', user_id: 'user', plan_id: 'plan', auto_pay_card_id: 'card',
    status: 'active', period: 'monthly', is_lifetime: false, auto_renew: true,
    ends_at: new Date(Date.now() - 60000).toISOString(),
    'plan.plan_program': 'monthly', 'plan.sort_order': 1, ...overrides,
  };
  let serveRequest;
  const calls = [];
  const db = {
    from(table) {
      const checks = [];
      const matches = data => checks.every(check => check(data));
      return {
        select() { return this; },
        eq(k, v) { checks.push(r => r[k] === v); return this; },
        neq(k, v) { checks.push(r => r[k] !== v); return this; },
        in(k, vs) { checks.push(r => vs.includes(r[k])); return this; },
        lte(k, v) { checks.push(r => r[k] <= v); return this; },
        gt(k, v) { checks.push(r => r[k] > v); return this; },
        gte() { return this; },
        limit() {
          return { data: table === 'user_subscriptions' && matches(row) ? [row] : [] };
        },
        maybeSingle() {
          const data = table === 'saved_cards'
            ? { id: 'card', user_id: 'user', card_token: 'fixture' }
            : { ...row, ...change };
          return { data: matches(data) ? data : null };
        },
      };
    },
    async rpc(name) {
      calls.push(name);
      if (name === 'compute_canonical_charge') {
        return { data: { ok: true, plan_id: 'plan', period: 'monthly', final_amount: 10 } };
      }
      assert.equal(name, 'claim_subscription_renewal_period');
      return { data: { ok: true, claimed: false } };
    },
  };
  runInNewContext(handler, {
    ...helpers, Response, serve: fn => { serveRequest = fn; }, createClient: () => db,
    Deno: { env: { get: key => key === 'MOYASAR_SECRET_KEY' ? 'sk_test_fixture' : 'fixture' } },
  });
  const response = await serveRequest({ method: 'POST', headers: { get: () => 'fixture' } });
  assert.equal(response.status, 200);
  return { calls, ...await response.json() };
}

test('excluded plans and operations never reach quoting', async () => {
  for (const row of [
    { 'plan.sort_order': 15 }, { is_lifetime: true }, { period: 'one_time' },
    { 'plan.plan_program': 'lifetime_one_time' }, { auto_renew: false },
  ]) {
    const result = await simulate(row);
    assert.equal(result.count, 0);
    assert.deepEqual(result.calls, []);
  }
});

test('changes after quote stop before claiming a period', async () => {
  for (const change of [{ auto_pay_card_id: 'other' }, { auto_renew: false }, { 'plan.sort_order': 15 }]) {
    const result = await simulate({}, change);
    assert.deepEqual(result.calls, ['compute_canonical_charge']);
    assert.equal(result.results[0].skipped, 'subscription_changed');
  }
});

test('a previously claimed period stops before billing', async () => {
  const result = await simulate({});
  assert.deepEqual(result.calls, ['compute_canonical_charge', 'claim_subscription_renewal_period']);
  assert.equal(result.results[0].skipped, 'period_claimed');
});
