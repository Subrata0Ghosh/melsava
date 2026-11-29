-- ============================================================================
-- Migration 025: End-to-End Feature Integration & Live Data Cleanup
--
-- Fixes & completes:
-- 1. Live data cleanup (Priya Sharma portrait asset, title-case cities,
--    archive stale past circles, backfill deterministic referral_codes)
-- 2. update_user_city(p_city) RPC to keep profiles.city synced with Map Picker
-- 3. boost_experience(p_experience_id) RPC wired to FeatureGateKeys.circleBoost
-- 4. get_my_referral_stats() & redeem_referral_code(p_code) wired to referrals
-- 5. get_pending_selfie_verifications() & resolve_selfie_verification(...)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Clean up stale/mismatched live data safely
-- ----------------------------------------------------------------------------
UPDATE public.profiles
   SET avatar_url = 'assets/images/priya_avatar.png',
       updated_at = now()
 WHERE id = 'e1111111-2222-3333-4444-555555555555'::uuid
   AND (
     avatar_url LIKE '%luxxwitcptqesmnqruld.supabase.co/storage/v1/object/public/avatars/e1111111%'
     OR COALESCE(avatar_url, '') = ''
   );

-- Normalize lowercase city labels across profiles
UPDATE public.profiles
   SET city = INITCAP(TRIM(city)),
       updated_at = now()
 WHERE city IS NOT NULL
   AND TRIM(city) != ''
   AND city = LOWER(city)
   AND city ~ '^[a-z\s]+$';

UPDATE public.experiences
   SET city = INITCAP(TRIM(city)),
       updated_at = now()
 WHERE city IS NOT NULL
   AND TRIM(city) != ''
   AND city = LOWER(city)
   AND city ~ '^[a-z\s]+$';

-- Mark past published events whose start time has already elapsed as completed
UPDATE public.experiences
   SET status = 'completed',
       updated_at = now()
 WHERE status = 'published'
   AND starts_at < now() - INTERVAL '2 hours';

-- Backfill unique referral codes (first 6 hex chars uppercased, collision-safe)
UPDATE public.profiles p
   SET referral_code = UPPER(SUBSTRING(REPLACE(p.id::TEXT, '-', '') FROM 1 FOR 6))
 WHERE COALESCE(TRIM(p.referral_code), '') = ''
   AND NOT EXISTS (
     SELECT 1
       FROM public.profiles other
      WHERE other.id != p.id
        AND UPPER(other.referral_code) = UPPER(SUBSTRING(REPLACE(p.id::TEXT, '-', '') FROM 1 FOR 6))
   );

-- Auto-assign referral_code on new profile creation
CREATE OR REPLACE FUNCTION public.assign_default_referral_code()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    IF COALESCE(TRIM(NEW.referral_code), '') = '' THEN
        NEW.referral_code := UPPER(SUBSTRING(REPLACE(NEW.id::TEXT, '-', '') FROM 1 FOR 6));
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_assign_default_referral_code ON public.profiles;
CREATE TRIGGER trg_assign_default_referral_code
    BEFORE INSERT ON public.profiles
    FOR EACH ROW
    EXECUTE FUNCTION public.assign_default_referral_code();

-- ----------------------------------------------------------------------------
-- 2. Sync user discovery city cleanly when changed via Location & Map Picker
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.update_user_city(p_city TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid   UUID := auth.uid();
    v_clean TEXT := TRIM(COALESCE(p_city, ''));
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    IF char_length(v_clean) < 2 OR char_length(v_clean) > 80 THEN
        RAISE EXCEPTION 'City name must be between 2 and 80 characters.';
    END IF;

    UPDATE public.profiles
       SET city       = v_clean,
           updated_at = now()
     WHERE id = v_uid;

    RETURN jsonb_build_object('success', TRUE, 'city', v_clean);
END;
$$;

REVOKE ALL ON FUNCTION public.update_user_city(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_user_city(TEXT) TO authenticated;

-- ----------------------------------------------------------------------------
-- 3. Boost Circle RPC (wired to FeatureGateKeys.circleBoost)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.boost_experience(p_experience_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid         UUID := auth.uid();
    v_host_id     UUID;
    v_has_plus    BOOLEAN := FALSE;
    v_credits     INTEGER := 0;
    v_boost_until TIMESTAMPTZ := now() + INTERVAL '7 days';
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT host_id INTO v_host_id
      FROM public.experiences
     WHERE id = p_experience_id
       FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Circle not found.';
    END IF;

    IF v_host_id != v_uid THEN
        RAISE EXCEPTION 'Only the host can boost this circle.';
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.user_entitlements ue
         WHERE ue.user_id = v_uid
           AND ue.plan_tier = 'plus'
           AND (ue.plus_expires_at IS NULL OR ue.plus_expires_at > now())
    ) INTO v_has_plus;

    SELECT COALESCE(credits_remaining, 0)
      INTO v_credits
      FROM public.user_pass_credits
     WHERE user_id = v_uid
       AND feature_key = 'circle_boost';

    IF NOT v_has_plus AND COALESCE(v_credits, 0) <= 0 THEN
        RAISE EXCEPTION 'CIRCLE_BOOST_PASS_REQUIRED';
    END IF;

    IF NOT v_has_plus AND COALESCE(v_credits, 0) > 0 THEN
        UPDATE public.user_pass_credits
           SET credits_remaining = credits_remaining - 1,
               updated_at = now()
         WHERE user_id = v_uid
           AND feature_key = 'circle_boost';
    END IF;

    UPDATE public.experiences
       SET is_boosted    = TRUE,
           boosted_until = v_boost_until,
           updated_at    = now()
     WHERE id = p_experience_id;

    RETURN jsonb_build_object(
        'success', TRUE,
        'experience_id', p_experience_id,
        'boosted_until', v_boost_until
    );
END;
$$;

REVOKE ALL ON FUNCTION public.boost_experience(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.boost_experience(UUID) TO authenticated;

-- ----------------------------------------------------------------------------
-- 4. Referrals: Stats & Code Redemption (Rewards both members in Closed Beta)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_my_referral_stats()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid            UUID := auth.uid();
    v_code           TEXT;
    v_invited_count  INTEGER := 0;
    v_already_used   BOOLEAN := FALSE;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT COALESCE(
        NULLIF(TRIM(referral_code), ''),
        UPPER(SUBSTRING(REPLACE(id::TEXT, '-', '') FROM 1 FOR 6))
    )
      INTO v_code
      FROM public.profiles
     WHERE id = v_uid;

    UPDATE public.profiles
       SET referral_code = v_code
     WHERE id = v_uid
       AND COALESCE(TRIM(referral_code), '') = '';

    SELECT COUNT(*)::INTEGER INTO v_invited_count
      FROM public.referrals
     WHERE referrer_id = v_uid;

    SELECT EXISTS (
        SELECT 1 FROM public.referrals WHERE referred_id = v_uid
    ) INTO v_already_used;

    RETURN jsonb_build_object(
        'referral_code', COALESCE(v_code, 'MELSAV'),
        'invited_count', v_invited_count,
        'already_redeemed', v_already_used
    );
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_referral_stats() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_my_referral_stats() TO authenticated;

CREATE OR REPLACE FUNCTION public.redeem_referral_code(p_code TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid         UUID := auth.uid();
    v_clean_code  TEXT := UPPER(TRIM(COALESCE(p_code, '')));
    v_referrer_id UUID;
    v_my_name     TEXT := 'A friend';
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    IF char_length(v_clean_code) < 4 THEN
        RAISE EXCEPTION 'Please enter a valid invite code.';
    END IF;

    IF EXISTS (SELECT 1 FROM public.referrals WHERE referred_id = v_uid) THEN
        RAISE EXCEPTION 'You have already redeemed a referral invite code.';
    END IF;

    SELECT id INTO v_referrer_id
      FROM public.profiles
     WHERE UPPER(COALESCE(
         NULLIF(TRIM(referral_code), ''),
         SUBSTRING(REPLACE(id::TEXT, '-', '') FROM 1 FOR 6)
     )) = v_clean_code
     LIMIT 1;

    IF v_referrer_id IS NULL THEN
        RAISE EXCEPTION 'Invite code not found. Double-check the 6-character code.';
    END IF;

    IF v_referrer_id = v_uid THEN
        RAISE EXCEPTION 'You cannot redeem your own invite code.';
    END IF;

    SELECT COALESCE(display_name, 'A friend') INTO v_my_name
      FROM public.profiles WHERE id = v_uid;

    INSERT INTO public.referrals (referrer_id, referred_id)
    VALUES (v_referrer_id, v_uid);

    -- Grant complimentary passes to both referrer and referred user
    INSERT INTO public.user_pass_credits (user_id, feature_key, credits_remaining, is_beta_claimed)
    VALUES
        (v_referrer_id, 'friend_plus_one', 3, TRUE),
        (v_referrer_id, 'unlimited_sparks', 3, TRUE),
        (v_uid, 'friend_plus_one', 3, TRUE),
        (v_uid, 'unlimited_sparks', 3, TRUE)
    ON CONFLICT (user_id, feature_key) DO UPDATE
       SET credits_remaining = public.user_pass_credits.credits_remaining + 2,
           is_beta_claimed   = TRUE,
           updated_at        = now();

    INSERT INTO public.app_notifications (user_id, type, title, message, body)
    VALUES (
        v_referrer_id,
        'referral_reward',
        'Invite Accepted! +2 Free Passes 🎁',
        v_my_name || ' joined MELSAVA with your code! You both received complimentary +1 Friend & Sparks passes.',
        v_my_name || ' joined MELSAVA with your code! You both received complimentary +1 Friend & Sparks passes.'
    );

    RETURN jsonb_build_object(
        'success', TRUE,
        'referrer_id', v_referrer_id,
        'reward', '+1 Bring a Friend & Unlimited Sparks passes unlocked!'
    );
END;
$$;

REVOKE ALL ON FUNCTION public.redeem_referral_code(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.redeem_referral_code(TEXT) TO authenticated;

-- ----------------------------------------------------------------------------
-- 5. Selfie Verification Moderator Queue & Approval RPCs
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS "selfie_update_mod" ON public.selfie_verifications;
CREATE POLICY "selfie_update_mod"
    ON public.selfie_verifications FOR UPDATE
    USING (public.is_moderator())
    WITH CHECK (public.is_moderator());

CREATE OR REPLACE FUNCTION public.get_pending_selfie_verifications()
RETURNS TABLE (
    verification_id UUID,
    user_id         UUID,
    display_name    TEXT,
    profile_avatar  TEXT,
    selfie_url      TEXT,
    pose_prompt     TEXT,
    status          TEXT,
    created_at      TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    IF NOT public.is_moderator() THEN
        RAISE EXCEPTION 'Moderator privileges required.';
    END IF;

    RETURN QUERY
    SELECT sv.id AS verification_id,
           sv.user_id,
           COALESCE(p.display_name, 'Member') AS display_name,
           COALESCE(p.avatar_url, '') AS profile_avatar,
           sv.selfie_url,
           sv.pose_prompt,
           sv.status,
           sv.created_at
      FROM public.selfie_verifications sv
      JOIN public.profiles p ON p.id = sv.user_id
     WHERE sv.status = 'pending'
     ORDER BY sv.created_at ASC
     LIMIT 50;
END;
$$;

REVOKE ALL ON FUNCTION public.get_pending_selfie_verifications() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_pending_selfie_verifications() TO authenticated;

CREATE OR REPLACE FUNCTION public.resolve_selfie_verification(
    p_verification_id UUID,
    p_decision        TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid       UUID := auth.uid();
    v_decision  TEXT := LOWER(TRIM(COALESCE(p_decision, '')));
    v_target_id UUID;
BEGIN
    IF NOT public.is_moderator() THEN
        RAISE EXCEPTION 'Moderator privileges required.';
    END IF;

    IF v_decision NOT IN ('approved', 'rejected') THEN
        RAISE EXCEPTION 'Invalid decision. Use approved or rejected.';
    END IF;

    UPDATE public.selfie_verifications
       SET status      = v_decision,
           reviewed_by = v_uid,
           reviewed_at = now()
     WHERE id = p_verification_id
       AND status = 'pending'
    RETURNING user_id INTO v_target_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Pending verification request not found.';
    END IF;

    IF v_decision = 'approved' THEN
        UPDATE public.profiles
           SET is_verified = TRUE,
               updated_at  = now()
         WHERE id = v_target_id;

        INSERT INTO public.app_notifications (user_id, type, title, message, body)
        VALUES (
            v_target_id,
            'verification_approved',
            'You''re Verified! ✅',
            'Your pose selfie passed review and your green Verified Member badge is now live.',
            'Your pose selfie passed review and your green Verified Member badge is now live.'
        );
    ELSE
        INSERT INTO public.app_notifications (user_id, type, title, message, body)
        VALUES (
            v_target_id,
            'verification_rejected',
            'Selfie Check Needed Again',
            'Your selfie couldn''t be matched clearly. Please retake a well-lit pose selfie from Settings.',
            'Your selfie couldn''t be matched clearly. Please retake a well-lit pose selfie from Settings.'
        );
    END IF;

    RETURN jsonb_build_object(
        'success', TRUE,
        'decision', v_decision,
        'user_id', v_target_id
    );
END;
$$;

REVOKE ALL ON FUNCTION public.resolve_selfie_verification(UUID, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.resolve_selfie_verification(UUID, TEXT) TO authenticated;
