import assert from "node:assert/strict";
import { test } from "node:test";
import {
  checkoutAllowsRole,
  checkoutSessionFields,
  referralCouponForInterval,
} from "./checkout_rules.ts";

test("only a landlord or admin can open referral checkout", () => {
  assert.equal(checkoutAllowsRole("landlord"), true);
  assert.equal(checkoutAllowsRole("admin"), true);
  assert.equal(checkoutAllowsRole("tenant"), false);
  assert.equal(checkoutAllowsRole("vendor"), false);
  assert.equal(checkoutAllowsRole(""), false);
});

test("monthly keeps one coupon and annual is skipped when its secret is empty", () => {
  assert.equal(referralCouponForInterval(false, {}), "elevo_landlord_referral_20");
  assert.equal(
    referralCouponForInterval(false, { monthly: "coupon_month" }),
    "coupon_month",
  );
  assert.equal(referralCouponForInterval(true, {}), null);
  assert.equal(
    referralCouponForInterval(true, { annual: "coupon_year" }),
    "coupon_year",
  );
});

test("checkout collects tax and a billing address like the payment links", () => {
  const fields = checkoutSessionFields({
    priceId: "price_test",
    userId: "user-1",
    email: "landlord@example.com",
    customerId: "cus_123",
    couponId: "elevo_landlord_referral_20",
    successUrl: "https://getelevo.app/app/#/choose-plan",
    cancelUrl: "https://getelevo.app/app/#/choose-plan",
  });
  assert.equal(fields["automatic_tax[enabled]"], "true");
  assert.equal(fields.billing_address_collection, "required");
  assert.equal(fields.customer, "cus_123");
  assert.equal(fields["customer_update[address]"], "auto");
  assert.equal(fields["customer_update[name]"], "auto");
  assert.equal(fields.customer_email, undefined);
  assert.equal(fields["subscription_data[trial_period_days]"], "7");
  assert.equal(fields["discounts[0][coupon]"], "elevo_landlord_referral_20");
});

test("an annual plan with no coupon secret has no discount", () => {
  const fields = checkoutSessionFields({
    priceId: "price_test",
    userId: "user-1",
    email: "landlord@example.com",
    couponId: null,
    successUrl: "https://getelevo.app/app/#/choose-plan",
    cancelUrl: "https://getelevo.app/app/#/choose-plan",
  });
  assert.equal(fields["discounts[0][coupon]"], undefined);
  assert.equal(fields.customer_email, "landlord@example.com");
});
