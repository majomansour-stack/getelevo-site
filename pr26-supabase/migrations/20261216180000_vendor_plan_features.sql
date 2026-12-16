-- Apply after 20261128140000_referral_claim_reward.sql.
-- Vendor plan features: public logos, reviews from completed jobs,
-- job contacts for the assigned vendor only, and no anonymous listing reads.

ALTER TABLE public.maintenance_requests
  ADD COLUMN IF NOT EXISTS vendor_user_id uuid;

-- ── Logos ──────────────────────────────────────────────────────────────────
INSERT INTO storage.buckets (id, name, public)
VALUES ('partner-logos', 'partner-logos', true)
ON CONFLICT (id) DO UPDATE SET public = true;

DROP POLICY IF EXISTS "partner-logos: public read" ON storage.objects;
CREATE POLICY "partner-logos: public read"
  ON storage.objects
  FOR SELECT
  TO public
  USING (bucket_id = 'partner-logos');

DROP POLICY IF EXISTS "partner-logos: vendor uploads own" ON storage.objects;
CREATE POLICY "partner-logos: vendor uploads own"
  ON storage.objects
  FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'partner-logos'
    AND (storage.foldername(name))[1] = auth.uid()::text
    AND public.current_user_role() = 'vendor'
  );

DROP POLICY IF EXISTS "partner-logos: vendor updates own" ON storage.objects;
CREATE POLICY "partner-logos: vendor updates own"
  ON storage.objects
  FOR UPDATE
  TO authenticated
  USING (
    bucket_id = 'partner-logos'
    AND (storage.foldername(name))[1] = auth.uid()::text
  )
  WITH CHECK (
    bucket_id = 'partner-logos'
    AND (storage.foldername(name))[1] = auth.uid()::text
    AND public.current_user_role() = 'vendor'
  );

DROP POLICY IF EXISTS "partner-logos: vendor deletes own" ON storage.objects;
CREATE POLICY "partner-logos: vendor deletes own"
  ON storage.objects
  FOR DELETE
  TO authenticated
  USING (
    bucket_id = 'partner-logos'
    AND (storage.foldername(name))[1] = auth.uid()::text
    AND public.current_user_role() = 'vendor'
  );

CREATE OR REPLACE FUNCTION public.set_my_partner_logo(p_url text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  me uuid := auth.uid();
  my_email text;
  listing_tier text;
BEGIN
  IF me IS NULL THEN
    RAISE EXCEPTION 'Sign in is required';
  END IF;
  IF public.current_user_role() IS DISTINCT FROM 'vendor' THEN
    RAISE EXCEPTION 'Only a vendor can set a company logo';
  END IF;
  SELECT lower(btrim(u.email)) INTO my_email
  FROM public.users u
  WHERE u.id = me;
  IF my_email IS NULL OR my_email = '' THEN
    RAISE EXCEPTION 'Your account has no email';
  END IF;
  SELECT lower(btrim(COALESCE(pl.tier, ''))) INTO listing_tier
  FROM public.partner_listings pl
  WHERE lower(btrim(COALESCE(pl.email, ''))) = my_email
    AND pl.status = 'active'
  ORDER BY pl.created_at DESC
  LIMIT 1;
  IF listing_tier IS NULL THEN
    RAISE EXCEPTION 'An active Featured listing is required';
  END IF;
  IF listing_tier NOT IN ('featured', 'preferred', 'platinum') THEN
    RAISE EXCEPTION 'Company logos are on Featured and higher plans';
  END IF;
  UPDATE public.partner_listings
  SET logo_url = NULLIF(btrim(COALESCE(p_url, '')), '')
  WHERE lower(btrim(COALESCE(email, ''))) = my_email
    AND status = 'active';
END;
$$;

REVOKE ALL ON FUNCTION public.set_my_partner_logo(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_my_partner_logo(text) TO authenticated, service_role;

-- ── Reviews ────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.vendor_reviews (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  job_id uuid NOT NULL REFERENCES public.maintenance_requests (id) ON DELETE CASCADE,
  vendor_user_id uuid NOT NULL,
  reviewer_id uuid NOT NULL,
  stars integer NOT NULL CHECK (stars BETWEEN 1 AND 5),
  body text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT vendor_reviews_body_len CHECK (body IS NULL OR char_length(body) <= 400),
  CONSTRAINT vendor_reviews_one_per_job UNIQUE (job_id, reviewer_id)
);

ALTER TABLE public.vendor_reviews ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.vendor_reviews FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.vendor_reviews TO authenticated;
GRANT ALL ON public.vendor_reviews TO service_role;

CREATE OR REPLACE FUNCTION public.can_review_vendor_job(p_job uuid)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  mr public.maintenance_requests%ROWTYPE;
  unit_tenant uuid;
BEGIN
  IF auth.uid() IS NULL OR p_job IS NULL THEN
    RETURN false;
  END IF;
  SELECT * INTO mr FROM public.maintenance_requests WHERE id = p_job;
  IF NOT FOUND THEN
    RETURN false;
  END IF;
  IF lower(btrim(COALESCE(mr.status, ''))) NOT IN ('resolved', 'closed', 'completed') THEN
    RETURN false;
  END IF;
  IF mr.vendor_id IS NULL AND mr.vendor_user_id IS NULL THEN
    RETURN false;
  END IF;
  SELECT u.tenant_id INTO unit_tenant FROM public.units u WHERE u.id = mr.unit_id;
  RETURN mr.landlord_id = auth.uid()
    OR mr.tenant_id = auth.uid()
    OR unit_tenant = auth.uid();
END;
$$;

REVOKE ALL ON FUNCTION public.can_review_vendor_job(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_review_vendor_job(uuid) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.vendor_reviews_stamp()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  mr public.maintenance_requests%ROWTYPE;
  vendor_uid uuid;
BEGIN
  IF NOT public.can_review_vendor_job(NEW.job_id) THEN
    RAISE EXCEPTION 'You can review a vendor only after their job is completed';
  END IF;
  SELECT * INTO mr FROM public.maintenance_requests WHERE id = NEW.job_id;
  vendor_uid := mr.vendor_user_id;
  IF vendor_uid IS NULL AND mr.vendor_id IS NOT NULL THEN
    SELECT u.id INTO vendor_uid
    FROM public.users u
    WHERE u.id = mr.vendor_id
      AND u.role = 'vendor';
  END IF;
  IF vendor_uid IS NULL AND mr.vendor_id IS NOT NULL THEN
    SELECT u.id INTO vendor_uid
    FROM public.vendors v
    JOIN public.users u ON lower(btrim(u.email)) = lower(btrim(v.email))
    WHERE v.id = mr.vendor_id
      AND u.role = 'vendor'
    LIMIT 1;
  END IF;
  IF vendor_uid IS NULL THEN
    RAISE EXCEPTION 'This job has no vendor';
  END IF;
  NEW.vendor_user_id := vendor_uid;
  NEW.reviewer_id := auth.uid();
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS vendor_reviews_stamp ON public.vendor_reviews;
CREATE TRIGGER vendor_reviews_stamp
  BEFORE INSERT OR UPDATE ON public.vendor_reviews
  FOR EACH ROW
  EXECUTE FUNCTION public.vendor_reviews_stamp();

REVOKE ALL ON FUNCTION public.vendor_reviews_stamp() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.refresh_partner_listing_rating(p_vendor uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  vendor_email text;
BEGIN
  SELECT lower(btrim(u.email)) INTO vendor_email
  FROM public.users u
  WHERE u.id = p_vendor;
  IF vendor_email IS NULL OR vendor_email = '' THEN
    RETURN;
  END IF;
  UPDATE public.partner_listings pl
  SET
    rating = COALESCE((
      SELECT round(avg(r.stars)::numeric, 2)
      FROM public.vendor_reviews r
      JOIN public.users u ON u.id = r.vendor_user_id
      WHERE lower(btrim(u.email)) = vendor_email
    ), 0),
    review_count = COALESCE((
      SELECT count(*)
      FROM public.vendor_reviews r
      JOIN public.users u ON u.id = r.vendor_user_id
      WHERE lower(btrim(u.email)) = vendor_email
    ), 0)
  WHERE lower(btrim(COALESCE(pl.email, ''))) = vendor_email;
END;
$$;

CREATE OR REPLACE FUNCTION public.vendor_reviews_refresh_rating()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.refresh_partner_listing_rating(COALESCE(NEW.vendor_user_id, OLD.vendor_user_id));
  RETURN COALESCE(NEW, OLD);
END;
$$;

DROP TRIGGER IF EXISTS vendor_reviews_refresh_rating ON public.vendor_reviews;
CREATE TRIGGER vendor_reviews_refresh_rating
  AFTER INSERT OR UPDATE OR DELETE ON public.vendor_reviews
  FOR EACH ROW
  EXECUTE FUNCTION public.vendor_reviews_refresh_rating();

-- A typed rating does not stick. The columns come from vendor_reviews.
CREATE OR REPLACE FUNCTION public.partner_listings_keep_computed_rating()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  vendor_email text := lower(btrim(COALESCE(NEW.email, '')));
BEGIN
  IF vendor_email = '' THEN
    NEW.rating := 0;
    NEW.review_count := 0;
    RETURN NEW;
  END IF;
  SELECT
    COALESCE(round(avg(r.stars)::numeric, 2), 0),
    COALESCE(count(r.id), 0)
  INTO NEW.rating, NEW.review_count
  FROM public.vendor_reviews r
  JOIN public.users u ON u.id = r.vendor_user_id
  WHERE lower(btrim(u.email)) = vendor_email;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS partner_listings_keep_computed_rating ON public.partner_listings;
CREATE TRIGGER partner_listings_keep_computed_rating
  BEFORE INSERT OR UPDATE ON public.partner_listings
  FOR EACH ROW
  EXECUTE FUNCTION public.partner_listings_keep_computed_rating();

REVOKE ALL ON FUNCTION public.refresh_partner_listing_rating(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.vendor_reviews_refresh_rating() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.partner_listings_keep_computed_rating() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.refresh_partner_listing_rating(uuid) TO service_role;

DROP POLICY IF EXISTS "vendor_reviews: read active listings" ON public.vendor_reviews;
CREATE POLICY "vendor_reviews: read active listings"
  ON public.vendor_reviews
  FOR SELECT
  TO authenticated
  USING (
    reviewer_id = auth.uid()
    OR vendor_user_id = auth.uid()
    OR EXISTS (
      SELECT 1
      FROM public.partner_listings pl
      JOIN public.users u ON lower(btrim(u.email)) = lower(btrim(COALESCE(pl.email, '')))
      WHERE u.id = vendor_reviews.vendor_user_id
        AND pl.status = 'active'
    )
  );

DROP POLICY IF EXISTS "vendor_reviews: party inserts" ON public.vendor_reviews;
CREATE POLICY "vendor_reviews: party inserts"
  ON public.vendor_reviews
  FOR INSERT
  TO authenticated
  WITH CHECK (
    reviewer_id = auth.uid()
    AND public.can_review_vendor_job(job_id)
  );

DROP POLICY IF EXISTS "vendor_reviews: reviewer updates" ON public.vendor_reviews;
CREATE POLICY "vendor_reviews: reviewer updates"
  ON public.vendor_reviews
  FOR UPDATE
  TO authenticated
  USING (reviewer_id = auth.uid())
  WITH CHECK (
    reviewer_id = auth.uid()
    AND public.can_review_vendor_job(job_id)
  );

DROP POLICY IF EXISTS "vendor_reviews: reviewer deletes" ON public.vendor_reviews;
CREATE POLICY "vendor_reviews: reviewer deletes"
  ON public.vendor_reviews
  FOR DELETE
  TO authenticated
  USING (reviewer_id = auth.uid());

-- ── Job contacts ───────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.vendor_job_contacts()
RETURNS TABLE (
  job_id uuid,
  landlord_name text,
  landlord_email text,
  landlord_phone text,
  tenant_name text,
  tenant_phone text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    mr.id,
    landlord.full_name,
    landlord.email,
    landlord.phone,
    COALESCE(tenant.full_name, unit.tenant_name),
    tenant.phone
  FROM public.maintenance_requests mr
  LEFT JOIN public.units unit ON unit.id = mr.unit_id
  LEFT JOIN public.users landlord
    ON landlord.id = COALESCE(mr.landlord_id, unit.landlord_id)
  LEFT JOIN public.users tenant
    ON tenant.id = COALESCE(mr.tenant_id, unit.tenant_id)
  WHERE auth.uid() IS NOT NULL
    AND public.current_user_role() = 'vendor'
    AND lower(btrim(COALESCE(mr.status, ''))) IN (
      'submitted', 'open', 'assigned', 'in_progress', 'in progress',
      'resolved', 'closed', 'completed'
    )
    AND (
      mr.vendor_user_id = auth.uid()
      OR mr.vendor_id = auth.uid()
      OR EXISTS (
        SELECT 1
        FROM public.vendors v
        JOIN public.users u ON u.id = auth.uid()
        WHERE v.id = mr.vendor_id
          AND NULLIF(btrim(v.email), '') IS NOT NULL
          AND lower(btrim(v.email)) = lower(btrim(u.email))
      )
    );
$$;

REVOKE ALL ON FUNCTION public.vendor_job_contacts() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.vendor_job_contacts() TO authenticated, service_role;

-- ── Listings are not public to anonymous visitors ─────────────────────────
DROP POLICY IF EXISTS "Anyone can view active listings" ON public.partner_listings;
CREATE POLICY "Anyone can view active listings"
  ON public.partner_listings
  FOR SELECT
  TO authenticated
  USING (status = 'active');

REVOKE ALL ON public.partner_listings FROM anon;
