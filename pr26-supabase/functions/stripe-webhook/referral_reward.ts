// When a referrer earns the coupon. No Deno or network imports.

export type ReferrerReward =
  | "applyCoupon"
  | "holdUntilTheySubscribe"
  | "skip"
  | "notApplicableAnnual";

export function referralCouponForInterval(
  annual: boolean,
  env: { monthly?: string; annual?: string; legacy?: string },
): string | null {
  if (annual) {
    const annualId = (env.annual ?? "").trim();
    return annualId || null;
  }
  const monthly = (env.monthly ?? "").trim();
  if (monthly) return monthly;
  const legacy = (env.legacy ?? "").trim();
  if (legacy) return legacy;
  return "elevo_landlord_referral_20";
}

export function invoiceRewardsReferrer(eventType: string, amountPaid: number): boolean {
  if (amountPaid <= 0) return false;
  return eventType === "invoice.paid" || eventType === "invoice.payment_succeeded";
}

/// A trial does not qualify. Cancelling before a paid invoice skips the reward.
export function referrerRewardAction(input: {
  eventType?: string | null;
  amountPaid: number;
  annual: boolean;
  annualCouponId?: string | null;
  referrerSubscriptionId?: string | null;
  alreadyRewarded: boolean;
}): ReferrerReward {
  if (input.alreadyRewarded) return "skip";
  if (input.annual && !(input.annualCouponId ?? "").trim()) {
    return "notApplicableAnnual";
  }
  const type = (input.eventType ?? "").trim();
  if (!invoiceRewardsReferrer(type, input.amountPaid)) return "skip";
  if (!(input.referrerSubscriptionId ?? "").trim()) return "holdUntilTheySubscribe";
  return "applyCoupon";
}

export function subscriptionIsAnnual(subscription: {
  items?: { data?: Array<{ price?: { recurring?: { interval?: string } }; plan?: { interval?: string } }> };
}): boolean {
  const data = subscription.items?.data ?? [];
  for (const row of data) {
    const interval = row.price?.recurring?.interval ?? row.plan?.interval ?? "";
    if (interval === "year") return true;
  }
  return false;
}
