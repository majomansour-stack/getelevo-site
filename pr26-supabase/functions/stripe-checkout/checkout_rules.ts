// Pure checkout decisions. No Deno or network imports.

export const defaultMonthlyCoupon = "elevo_landlord_referral_20";

export function checkoutAllowsRole(role: string | null | undefined): boolean {
  const value = (role ?? "").trim().toLowerCase();
  return value === "landlord" || value === "admin";
}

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
  return defaultMonthlyCoupon;
}

export function checkoutSessionFields(input: {
  priceId: string;
  userId: string;
  email?: string;
  customerId?: string;
  couponId?: string | null;
  successUrl: string;
  cancelUrl: string;
  referralId?: string | null;
}): Record<string, string> {
  const fields: Record<string, string> = {
    mode: "subscription",
    "line_items[0][price]": input.priceId,
    "line_items[0][quantity]": "1",
    "subscription_data[trial_period_days]": "7",
    client_reference_id: input.userId,
    success_url: input.successUrl,
    cancel_url: input.cancelUrl,
    "metadata[user_id]": input.userId,
    "automatic_tax[enabled]": "true",
    billing_address_collection: "required",
  };
  const customer = (input.customerId ?? "").trim();
  if (customer) {
    fields.customer = customer;
    fields["customer_update[address]"] = "auto";
    fields["customer_update[name]"] = "auto";
  } else if ((input.email ?? "").trim()) {
    fields.customer_email = (input.email ?? "").trim();
  }
  const coupon = (input.couponId ?? "").trim();
  if (coupon) {
    fields["discounts[0][coupon]"] = coupon;
  }
  const referralId = (input.referralId ?? "").trim();
  if (referralId) fields["metadata[referral_id]"] = referralId;
  return fields;
}
