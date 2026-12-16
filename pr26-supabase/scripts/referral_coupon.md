# Landlord referral coupon

Do not run this against live until you mean to create the coupon.
The checkout function and the webhook do not create it.

Monthly plans keep one coupon. Create it once. The same id is safe to repeat:

```bash
curl https://api.stripe.com/v1/coupons \
  -u "$STRIPE_SECRET_KEY:" \
  -d id=elevo_landlord_referral_20 \
  -d percent_off=20 \
  -d duration=repeating \
  -d duration_in_months=3 \
  -d name="Landlord referral 20% for 3 months"
```

Annual plans are on hold. Until an annual coupon exists, leave
`STRIPE_REFERRAL_COUPON_ID_ANNUAL` unset. Checkout then applies no
referral discount on annual plans, and the referral row is stored as
`not_applicable_annual` for both the new landlord and the referrer.

When an annual coupon is approved, create a second coupon and set
`STRIPE_REFERRAL_COUPON_ID_ANNUAL` to its id.

Edge Function secrets:

- `STRIPE_PRICE_ESSENTIAL_MONTHLY`
- `STRIPE_PRICE_ESSENTIAL_ANNUAL`
- `STRIPE_PRICE_UNLIMITED_MONTHLY`
- `STRIPE_PRICE_UNLIMITED_ANNUAL`
- `STRIPE_REFERRAL_COUPON_ID_MONTHLY` optional. If unset, monthly uses
  `STRIPE_REFERRAL_COUPON_ID`, then `elevo_landlord_referral_20`.
- `STRIPE_REFERRAL_COUPON_ID_ANNUAL` optional. If unset, annual gets no
  referral discount.
- `STRIPE_REFERRAL_COUPON_ID` optional legacy monthly coupon.

`STRIPE_SECRET_KEY` and `STRIPE_WEBHOOK_SECRET` are already required.

The referrer's reward waits until the referred landlord's first invoice
is paid (`amount_paid` greater than 0). Cancelling during the trial
does not reward the referrer. Add these events on the existing webhook
endpoint, and keep the ones already there:

- `checkout.session.completed`
- `customer.subscription.created`
- `customer.subscription.updated`
- `customer.subscription.deleted`
- `invoice.payment_failed`
- `invoice.paid`
- `invoice.payment_succeeded`

Deploy `stripe-checkout` with JWT verification left on, and redeploy
`stripe-webhook`. A missing key, price, or coupon must not stop a
landlord from subscribing: the app opens the normal Payment Link instead.
