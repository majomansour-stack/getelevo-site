import assert from "node:assert/strict";
import { test } from "node:test";
import {
  referrerRewardAction,
  subscriptionIsAnnual,
} from "./referral_reward.ts";

test("a trial does not reward the referrer", () => {
  assert.equal(
    referrerRewardAction({
      eventType: "customer.subscription.updated",
      amountPaid: 0,
      annual: false,
      referrerSubscriptionId: "sub_referrer",
      alreadyRewarded: false,
    }),
    "skip",
  );
});

test("the first paid invoice rewards once, and a zero invoice does not", () => {
  assert.equal(
    referrerRewardAction({
      eventType: "invoice.paid",
      amountPaid: 0,
      annual: false,
      referrerSubscriptionId: "sub_referrer",
      alreadyRewarded: false,
    }),
    "skip",
  );
  assert.equal(
    referrerRewardAction({
      eventType: "invoice.paid",
      amountPaid: 3999,
      annual: false,
      referrerSubscriptionId: "sub_referrer",
      alreadyRewarded: false,
    }),
    "applyCoupon",
  );
  assert.equal(
    referrerRewardAction({
      eventType: "invoice.payment_succeeded",
      amountPaid: 3999,
      annual: false,
      referrerSubscriptionId: null,
      alreadyRewarded: false,
    }),
    "holdUntilTheySubscribe",
  );
  assert.equal(
    referrerRewardAction({
      eventType: "invoice.payment_succeeded",
      amountPaid: 3999,
      annual: false,
      referrerSubscriptionId: "sub_referrer",
      alreadyRewarded: true,
    }),
    "skip",
  );
});

test("annual without a coupon secret records no reward for either side", () => {
  assert.equal(
    referrerRewardAction({
      eventType: "invoice.paid",
      amountPaid: 29900,
      annual: true,
      annualCouponId: "",
      referrerSubscriptionId: "sub_referrer",
      alreadyRewarded: false,
    }),
    "notApplicableAnnual",
  );
  assert.equal(
    referrerRewardAction({
      eventType: "invoice.paid",
      amountPaid: 29900,
      annual: true,
      annualCouponId: "coupon_year",
      referrerSubscriptionId: "sub_referrer",
      alreadyRewarded: false,
    }),
    "applyCoupon",
  );
});

test("a yearly price is the annual interval", () => {
  assert.equal(
    subscriptionIsAnnual({
      items: { data: [{ price: { recurring: { interval: "year" } } }] },
    }),
    true,
  );
  assert.equal(
    subscriptionIsAnnual({
      items: { data: [{ price: { recurring: { interval: "month" } } }] },
    }),
    false,
  );
});
