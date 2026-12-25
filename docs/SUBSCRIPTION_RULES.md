# Subscription rules and unresolved implementation

These are requested rules, not a claim that they are implemented:

- Monthly and yearly subscriptions may renew only with explicit consent.
  Exclude plan 15 from sale and renewal. Keep the original owner's active
  entitlement, without a catalog card or a disabled purchase option.
  Single-operation credits must never renew.
- Charge at the due time, stop future charges after cancellation, and prevent
  duplicate or concurrent charges for the same subscription period.
- Confirm payment server-side before granting a paid period. Keep invoice,
  payment, subscription and audit records consistent.
- Separate money, duration and each entitlement type. Carry eligible rights
  with their original expiry and consume compatible older rights first.
  Do not credit the same monetary value twice.
- Admin promotions require server-side validation and recorded conditions.
- Treat subscription VAT and real-estate transaction taxes separately.
  Verify applicable legal requirements before implementing tax calculations
  or electronic-invoice compliance; the 5% rate must not be generalized to
  every real-estate service.

Unresolved: financial valuation and eligibility details where existing plan
policy does not establish them, gateway recurring-payment capability and
merchant activation, and the full atomic renewal and entitlement design.
