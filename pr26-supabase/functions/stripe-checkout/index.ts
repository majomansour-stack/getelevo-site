// Creates a Stripe Checkout Session for a landlord plan.
// A referred landlord gets the referral coupon on the session when one
// applies. The 7-day trial stays. Tax and billing address match the
// Payment Links. This function does not create the coupon.
//
// A tenant or vendor is rejected with 403. Any missing key, price, or
// coupon configuration returns fallback: true so the app can open the
// normal Payment Link instead of blocking the landlord.
//
// Secrets:
//   STRIPE_SECRET_KEY
//   STRIPE_PRICE_ESSENTIAL_MONTHLY
//   STRIPE_PRICE_ESSENTIAL_ANNUAL
//   STRIPE_PRICE_UNLIMITED_MONTHLY
//   STRIPE_PRICE_UNLIMITED_ANNUAL
//   STRIPE_REFERRAL_COUPON_ID_MONTHLY  (optional; falls back to the legacy id)
//   STRIPE_REFERRAL_COUPON_ID_ANNUAL   (optional; annual gets no discount if unset)
//   STRIPE_REFERRAL_COUPON_ID          (optional legacy monthly coupon)
//
// Verify JWT stays on. The caller must be signed in.

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import {
  checkoutAllowsRole,
  checkoutSessionFields,
  referralCouponForInterval,
} from "./checkout_rules.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

const PRICE_KEYS: Record<string, string> = {
  "essential:monthly": "STRIPE_PRICE_ESSENTIAL_MONTHLY",
  "essential:annual": "STRIPE_PRICE_ESSENTIAL_ANNUAL",
  "unlimited:monthly": "STRIPE_PRICE_UNLIMITED_MONTHLY",
  "unlimited:annual": "STRIPE_PRICE_UNLIMITED_ANNUAL",
};

serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "POST only" }, 405);

  const stripeKey = Deno.env.get("STRIPE_SECRET_KEY") ?? "";
  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const anon = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.toLowerCase().startsWith("bearer ")) {
    return json({ error: "Sign in is required." }, 401);
  }
  if (!supabaseUrl || !anon) {
    return json({ error: "Checkout is not configured yet.", fallback: true }, 500);
  }
  const userClient = createClient(supabaseUrl, anon, {
    global: { headers: { Authorization: authHeader } },
  });
  const { data: userData, error: userError } = await userClient.auth.getUser();
  if (userError || !userData.user) return json({ error: "Sign in is required." }, 401);

  let role = "";
  let customerId = "";
  if (serviceKey) {
    const admin = createClient(supabaseUrl, serviceKey);
    const { data: account } = await admin
      .from("users")
      .select("role, stripe_customer_id")
      .eq("id", userData.user.id)
      .maybeSingle();
    role = typeof account?.role === "string" ? account.role : "";
    customerId = typeof account?.stripe_customer_id === "string"
      ? account.stripe_customer_id
      : "";
  }
  if (!role) {
    const meta = userData.user.user_metadata?.role;
    role = typeof meta === "string" ? meta : "";
  }
  if (!checkoutAllowsRole(role)) {
    return json({ error: "Only a landlord can subscribe here." }, 403);
  }

  if (!stripeKey) {
    return json({ error: "Checkout is not configured yet.", fallback: true }, 500);
  }

  let body: { plan?: string; annual?: boolean } = {};
  try {
    body = await req.json();
  } catch {
    body = {};
  }
  const plan = (body.plan ?? "").trim().toLowerCase();
  if (plan !== "essential" && plan !== "unlimited") {
    return json({ error: "Choose Essential or Unlimited." }, 400);
  }
  const annual = body.annual === true;
  const priceEnv = PRICE_KEYS[`${plan}:${annual ? "annual" : "monthly"}`];
  const priceId = Deno.env.get(priceEnv) ?? "";
  if (!priceId) {
    return json({
      error: "This plan is not ready for referral checkout yet.",
      fallback: true,
    }, 500);
  }

  if (!serviceKey) {
    return json({ error: "Checkout is not configured yet.", fallback: true }, 500);
  }
  const admin = createClient(supabaseUrl, serviceKey);
  const { data: referral } = await admin
    .from("referrals")
    .select("id, status")
    .eq("referred_id", userData.user.id)
    .maybeSingle();

  const coupon = referralCouponForInterval(annual, {
    monthly: Deno.env.get("STRIPE_REFERRAL_COUPON_ID_MONTHLY") ?? "",
    annual: Deno.env.get("STRIPE_REFERRAL_COUPON_ID_ANNUAL") ?? "",
    legacy: Deno.env.get("STRIPE_REFERRAL_COUPON_ID") ?? "",
  });
  const origin = req.headers.get("origin") ?? "https://getelevo.app/app";
  const returnUrl = origin.includes("localhost")
    ? `${origin}/#/choose-plan`
    : "https://getelevo.app/app/#/choose-plan";

  const fields = checkoutSessionFields({
    priceId,
    userId: userData.user.id,
    email: userData.user.email ?? "",
    customerId,
    couponId: referral?.id ? coupon : null,
    successUrl: returnUrl,
    cancelUrl: returnUrl,
    referralId: referral?.id as string | undefined,
  });

  const response = await fetch("https://api.stripe.com/v1/checkout/sessions", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${stripeKey}`,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: new URLSearchParams(fields),
  });
  const payload = await response.json();
  if (!response.ok) {
    const message = typeof payload?.error?.message === "string"
      ? payload.error.message
      : "Could not open checkout.";
    return json({ error: message, fallback: true }, 502);
  }
  return json({ url: payload.url });
});
