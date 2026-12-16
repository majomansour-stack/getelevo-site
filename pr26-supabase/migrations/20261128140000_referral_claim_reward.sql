-- Apply after 20261128130000_landlord_referrals.sql.
-- One public rejection for every invalid or ineligible code, except when
-- the code belongs to the caller. A pair cannot refer each other.
-- Annual plans with no annual coupon are recorded as not_applicable_annual.

ALTER TABLE public.referrals
  ADD COLUMN IF NOT EXISTS billing_interval text;

ALTER TABLE public.referrals DROP CONSTRAINT IF EXISTS referrals_status;
ALTER TABLE public.referrals
  ADD CONSTRAINT referrals_status
  CHECK (status IN ('linked', 'reward_pending', 'rewarded', 'not_applicable_annual'));

ALTER TABLE public.referrals DROP CONSTRAINT IF EXISTS referrals_billing_interval;
ALTER TABLE public.referrals
  ADD CONSTRAINT referrals_billing_interval
  CHECK (billing_interval IS NULL OR billing_interval IN ('monthly', 'annual'));

CREATE OR REPLACE FUNCTION public.claim_referral_code(p_code text)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  normalized text := upper(btrim(COALESCE(p_code, '')));
  owner uuid;
  role text;
  sub_id text;
  status text;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'Sign in is required';
  END IF;
  SELECT u.role, u.stripe_subscription_id, u.subscription_status
    INTO role, sub_id, status
  FROM public.users u
  WHERE u.id = uid;
  IF role IS DISTINCT FROM 'landlord' AND role IS DISTINCT FROM 'admin' THEN
    RAISE EXCEPTION 'That referral code can''t be used';
  END IF;
  IF normalized !~ '^ELEVO-[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{4}$' THEN
    RAISE EXCEPTION 'That referral code can''t be used';
  END IF;
  SELECT user_id INTO owner FROM public.referral_codes WHERE code = normalized;
  IF owner IS NULL THEN
    RAISE EXCEPTION 'That referral code can''t be used';
  END IF;
  IF owner = uid THEN
    RAISE EXCEPTION 'You cannot use your own code';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.referrals r
    WHERE r.referrer_id = uid AND r.referred_id = owner
  ) THEN
    RAISE EXCEPTION 'That referral code can''t be used';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.referrals r
    WHERE r.referred_id = uid AND r.code = normalized
  ) THEN
    RETURN 'ok';
  END IF;
  IF EXISTS (SELECT 1 FROM public.referrals r WHERE r.referred_id = uid) THEN
    RAISE EXCEPTION 'That referral code can''t be used';
  END IF;
  -- A new landlord is status 'trial' with no Stripe subscription. That
  -- account can still claim a code. Stripe 'trialing' is stored as
  -- 'trial' only after stripe_subscription_id is set, which blocks here.
  IF NULLIF(btrim(COALESCE(sub_id, '')), '') IS NOT NULL
     OR lower(COALESCE(status, '')) IN ('active', 'trialing') THEN
    RAISE EXCEPTION 'That referral code can''t be used';
  END IF;
  BEGIN
    INSERT INTO public.referrals (referrer_id, referred_id, code, status)
    VALUES (owner, uid, normalized, 'linked');
  EXCEPTION WHEN unique_violation THEN
    IF EXISTS (
      SELECT 1 FROM public.referrals r
      WHERE r.referred_id = uid AND r.code = normalized
    ) THEN
      RETURN 'ok';
    END IF;
    RAISE EXCEPTION 'That referral code can''t be used';
  END;
  RETURN 'ok';
END;
$$;
