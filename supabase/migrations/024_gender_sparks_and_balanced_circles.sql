-- ============================================================================
-- Migration 024: Gender & Attraction Preferences, Balanced-Mix Circles (50/50),
--                Daily "Sparks" Opposite-Gender Discovery & "See Who Sparked You"
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Gender & Attraction Preferences on profiles + Sync Trigger
-- ----------------------------------------------------------------------------
ALTER TABLE public.profiles
    ADD COLUMN IF NOT EXISTS gender TEXT
        CHECK (gender IN ('man', 'woman', 'non_binary', 'prefer_not_to_say')),
    ADD COLUMN IF NOT EXISTS interested_in TEXT NOT NULL DEFAULT 'everyone'
        CHECK (interested_in IN ('women', 'men', 'everyone', 'friends_only'));

CREATE OR REPLACE FUNCTION public.sync_gender_from_discovery_prefs()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_gender        TEXT;
    v_interested_in TEXT;
BEGIN
    v_gender := LOWER(TRIM(COALESCE(NEW.discovery_preferences->>'gender', '')));
    v_interested_in := LOWER(TRIM(COALESCE(NEW.discovery_preferences->>'interested_in', '')));

    IF v_gender IN ('man', 'woman', 'non_binary', 'prefer_not_to_say') THEN
        UPDATE public.profiles
           SET gender = v_gender,
               updated_at = now()
         WHERE id = NEW.user_id;
    END IF;

    IF v_interested_in IN ('women', 'men', 'everyone', 'friends_only') THEN
        UPDATE public.profiles
           SET interested_in = v_interested_in,
               updated_at = now()
         WHERE id = NEW.user_id;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_gender_from_discovery_prefs ON public.profile_private;
CREATE TRIGGER trg_sync_gender_from_discovery_prefs
    AFTER INSERT OR UPDATE OF discovery_preferences ON public.profile_private
    FOR EACH ROW
    EXECUTE FUNCTION public.sync_gender_from_discovery_prefs();

-- ----------------------------------------------------------------------------
-- 2. Balanced-Mix Circles (50/50 Gender Ratio Enforcement)
-- ----------------------------------------------------------------------------
ALTER TABLE public.experiences
    ADD COLUMN IF NOT EXISTS is_gender_balanced BOOLEAN NOT NULL DEFAULT FALSE;

CREATE OR REPLACE FUNCTION public.join_experience(p_experience_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid                   UUID := auth.uid();
    v_onboarding_completed  BOOLEAN := FALSE;
    v_is_suspended          BOOLEAN := FALSE;
    v_age_verified          BOOLEAN := FALSE;
    v_caller_gender         TEXT;
    v_exp_status            public.experience_status;
    v_mod_status            TEXT;
    v_host_id               UUID;
    v_starts_at             TIMESTAMPTZ;
    v_max_participants      INTEGER;
    v_is_gender_balanced    BOOLEAN := FALSE;
    v_existing_status       public.member_status;
    v_current_joined        INTEGER := 0;
    v_same_gender_joined    INTEGER := 0;
    v_half_cap              INTEGER := 0;
    v_new_status            public.member_status;
    v_waitlist_count        INTEGER := 0;
    v_now                   TIMESTAMPTZ := now();
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Please sign in to join an experience.';
    END IF;

    SELECT p.onboarding_completed, p.is_suspended, p.gender, COALESCE(pp.age_verified, FALSE)
      INTO v_onboarding_completed, v_is_suspended, v_caller_gender, v_age_verified
      FROM public.profiles p
      LEFT JOIN public.profile_private pp ON pp.user_id = p.id
     WHERE p.id = v_uid;

    IF NOT FOUND OR v_onboarding_completed IS NOT TRUE THEN
        RAISE EXCEPTION 'Please complete your profile onboarding before joining experiences.';
    END IF;

    IF v_is_suspended IS TRUE THEN
        RAISE EXCEPTION 'Your account is currently unable to join experiences.';
    END IF;

    IF v_age_verified IS NOT TRUE THEN
        RAISE EXCEPTION 'Adult eligibility (18+) verification is required to join experiences.';
    END IF;

    SELECT status,
           COALESCE(moderation_status, 'approved'),
           host_id,
           starts_at,
           max_participants,
           COALESCE(is_gender_balanced, FALSE)
      INTO v_exp_status, v_mod_status, v_host_id, v_starts_at, v_max_participants, v_is_gender_balanced
      FROM public.experiences
     WHERE id = p_experience_id
       FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'This experience could not be found.';
    END IF;

    IF v_exp_status != 'published' OR v_mod_status != 'approved' THEN
        RAISE EXCEPTION 'This experience is not currently open for joining.';
    END IF;

    IF v_starts_at IS NOT NULL AND v_starts_at <= v_now THEN
        RAISE EXCEPTION 'This experience has already started or passed.';
    END IF;

    IF EXISTS (
        SELECT 1
          FROM public.blocks ub
         WHERE (ub.blocker_id = v_uid AND ub.blocked_id = v_host_id)
            OR (ub.blocker_id = v_host_id AND ub.blocked_id = v_uid)
    ) THEN
        RAISE EXCEPTION 'You cannot join this circle due to privacy safety settings.';
    END IF;

    IF EXISTS (
        SELECT 1
          FROM public.experience_members em
          JOIN public.blocks ub
            ON (ub.blocker_id = v_uid AND ub.blocked_id = em.user_id)
            OR (ub.blocker_id = em.user_id AND ub.blocked_id = v_uid)
         WHERE em.experience_id = p_experience_id
           AND em.status IN ('joined', 'attended')
    ) THEN
        RAISE EXCEPTION 'This circle conflicts with your blocked-profiles safety list.';
    END IF;

    SELECT status
      INTO v_existing_status
      FROM public.experience_members
     WHERE experience_id = p_experience_id
       AND user_id = v_uid;

    IF v_existing_status IN ('joined', 'waitlisted', 'attended') THEN
        SELECT
            COALESCE(COUNT(*) FILTER (WHERE status IN ('joined', 'attended')), 0)::INTEGER,
            COALESCE(COUNT(*) FILTER (WHERE status = 'waitlisted'), 0)::INTEGER
          INTO v_current_joined, v_waitlist_count
          FROM public.experience_members
         WHERE experience_id = p_experience_id;

        RETURN jsonb_build_object(
            'status', v_existing_status::TEXT,
            'already_member', TRUE,
            'current_participants', v_current_joined,
            'max_participants', v_max_participants,
            'waitlist_count', v_waitlist_count
        );
    END IF;

    SELECT COALESCE(COUNT(*), 0)::INTEGER
      INTO v_current_joined
      FROM public.experience_members
     WHERE experience_id = p_experience_id
       AND status IN ('joined', 'attended');

    IF v_max_participants IS NULL OR v_current_joined < v_max_participants THEN
        v_new_status := 'joined';

        -- Balanced Mix enforcement: keep spots balanced between men & women
        IF v_is_gender_balanced AND v_max_participants IS NOT NULL AND v_max_participants >= 2 THEN
            IF v_caller_gender IS NULL OR v_caller_gender = 'prefer_not_to_say' THEN
                RAISE EXCEPTION 'Please set your gender (Man / Woman / Non-binary) in Edit Profile to join a Balanced Mix circle.';
            END IF;

            IF v_caller_gender IN ('man', 'woman') THEN
                v_half_cap := CEIL(v_max_participants::NUMERIC / 2.0)::INTEGER;
                SELECT COALESCE(COUNT(*), 0)::INTEGER
                  INTO v_same_gender_joined
                  FROM public.experience_members em
                  JOIN public.profiles p ON p.id = em.user_id
                 WHERE em.experience_id = p_experience_id
                   AND em.status IN ('joined', 'attended')
                   AND p.gender = v_caller_gender;

                IF v_same_gender_joined >= v_half_cap THEN
                    v_new_status := 'waitlisted';
                END IF;
            END IF;
        END IF;
    ELSE
        v_new_status := 'waitlisted';
    END IF;

    INSERT INTO public.experience_members (
        experience_id, user_id, status, joined_at, cancelled_at, created_at
    )
    VALUES (
        p_experience_id, v_uid, v_new_status, v_now, NULL, v_now
    )
    ON CONFLICT (experience_id, user_id) DO UPDATE
      SET status       = EXCLUDED.status,
          joined_at    = v_now,
          cancelled_at = NULL;

    SELECT
        COALESCE(COUNT(*) FILTER (WHERE status IN ('joined', 'attended')), 0)::INTEGER,
        COALESCE(COUNT(*) FILTER (WHERE status = 'waitlisted'), 0)::INTEGER
      INTO v_current_joined, v_waitlist_count
      FROM public.experience_members
     WHERE experience_id = p_experience_id;

    RETURN jsonb_build_object(
        'status', v_new_status::TEXT,
        'already_member', FALSE,
        'current_participants', v_current_joined,
        'max_participants', v_max_participants,
        'waitlist_count', v_waitlist_count
    );
END;
$$;

REVOKE ALL ON FUNCTION public.join_experience(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.join_experience(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_circle_gender_breakdown(p_experience_ids UUID[])
RETURNS TABLE (
    experience_id UUID,
    men_joined    INTEGER,
    women_joined  INTEGER,
    other_joined  INTEGER
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
    SELECT em.experience_id,
           COALESCE(COUNT(*) FILTER (WHERE p.gender = 'man'), 0)::INTEGER AS men_joined,
           COALESCE(COUNT(*) FILTER (WHERE p.gender = 'woman'), 0)::INTEGER AS women_joined,
           COALESCE(COUNT(*) FILTER (WHERE p.gender IS NULL OR p.gender NOT IN ('man', 'woman')), 0)::INTEGER AS other_joined
      FROM public.experience_members em
      JOIN public.profiles p ON p.id = em.user_id
     WHERE em.experience_id = ANY(p_experience_ids)
       AND em.status IN ('joined', 'attended')
     GROUP BY em.experience_id;
$$;

REVOKE ALL ON FUNCTION public.get_circle_gender_breakdown(UUID[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_circle_gender_breakdown(UUID[]) TO authenticated, anon;

-- ----------------------------------------------------------------------------
-- 3. Feature Gates for Daily Sparks & "See Who Sparked You"
-- ----------------------------------------------------------------------------
INSERT INTO public.feature_gates (
    feature_key, title, description, gate_type, beta_mode, pass_price_inr, pass_price_usd, plus_included
) VALUES
    ('unlimited_sparks', 'Unlimited Daily Sparks', 'Send unlimited Sparks and meetup invites every day without the 5/day limit.', 'plus', 'beta_free_claim', 99, 1.99, TRUE),
    ('see_who_sparked', 'See Who Sparked You', 'Reveal everyone nearby who already sent you a Spark and match instantly.', 'plus', 'beta_free_claim', 149, 2.99, TRUE)
ON CONFLICT (feature_key) DO NOTHING;

-- ----------------------------------------------------------------------------
-- 4. Daily Sparks ("Man sees Woman / Woman sees Man") Table & RPCs
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.profile_sparks (
    id                   UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    sender_id            UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    receiver_id          UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    action               TEXT NOT NULL CHECK (action IN ('spark', 'pass')),
    invite_experience_id UUID REFERENCES public.experiences(id) ON DELETE SET NULL,
    created_at           TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (sender_id, receiver_id),
    CONSTRAINT chk_no_self_spark CHECK (sender_id != receiver_id)
);

CREATE INDEX IF NOT EXISTS idx_profile_sparks_receiver_action
    ON public.profile_sparks(receiver_id, action, created_at DESC);

ALTER TABLE public.profile_sparks ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "profile_sparks_select_own" ON public.profile_sparks;
CREATE POLICY "profile_sparks_select_own"
    ON public.profile_sparks FOR SELECT
    USING (auth.uid() = sender_id);

DROP POLICY IF EXISTS "profile_sparks_insert_own" ON public.profile_sparks;
CREATE POLICY "profile_sparks_insert_own"
    ON public.profile_sparks FOR INSERT
    WITH CHECK (auth.uid() = sender_id);

DROP POLICY IF EXISTS "profile_sparks_update_own" ON public.profile_sparks;
CREATE POLICY "profile_sparks_update_own"
    ON public.profile_sparks FOR UPDATE
    USING (auth.uid() = sender_id)
    WITH CHECK (auth.uid() = sender_id);

CREATE OR REPLACE FUNCTION public.get_daily_sparks_deck(p_limit INTEGER DEFAULT 15)
RETURNS TABLE (
    user_id           UUID,
    display_name      TEXT,
    avatar_url        TEXT,
    bio               TEXT,
    city              TEXT,
    gender            TEXT,
    is_verified       BOOLEAN,
    primary_intent    TEXT,
    interests         TEXT[],
    sparks_remaining  INTEGER,
    unlimited_sparks  BOOLEAN
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid               UUID := auth.uid();
    v_my_city           TEXT := '';
    v_my_gender         TEXT;
    v_my_interested     TEXT := 'everyone';
    v_sent_24h          INTEGER := 0;
    v_unlimited         BOOLEAN := FALSE;
    v_remaining         INTEGER := 5;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT COALESCE(p.city, ''), p.gender, COALESCE(p.interested_in, 'everyone')
      INTO v_my_city, v_my_gender, v_my_interested
      FROM public.profiles p
     WHERE p.id = v_uid;

    SELECT EXISTS (
        SELECT 1 FROM public.user_entitlements ue
         WHERE ue.user_id = v_uid
           AND ue.plan_tier = 'plus'
           AND (ue.plus_expires_at IS NULL OR ue.plus_expires_at > now())
    ) OR EXISTS (
        SELECT 1 FROM public.user_pass_credits upc
         WHERE upc.user_id = v_uid
           AND upc.feature_key = 'unlimited_sparks'
           AND upc.credits_remaining > 0
    ) INTO v_unlimited;

    SELECT COALESCE(COUNT(*), 0)::INTEGER
      INTO v_sent_24h
      FROM public.profile_sparks ps
     WHERE ps.sender_id = v_uid
       AND ps.action = 'spark'
       AND ps.created_at >= now() - INTERVAL '24 hours';

    v_remaining := CASE WHEN v_unlimited THEN 999 ELSE GREATEST(0, 5 - v_sent_24h) END;

    RETURN QUERY
    SELECT p.id AS user_id,
           p.display_name,
           COALESCE(p.avatar_url, '') AS avatar_url,
           COALESCE(p.bio, '') AS bio,
           COALESCE(p.city, '') AS city,
           p.gender,
           p.is_verified,
           COALESCE((
               SELECT it.name
                 FROM public.profile_intentions pi
                 JOIN public.intentions it ON it.id = pi.intention_id
                WHERE pi.profile_id = p.id
                ORDER BY pi.is_primary DESC
                LIMIT 1
           ), 'Open to discovering') AS primary_intent,
           COALESCE((
               SELECT ARRAY_AGG(i.name ORDER BY i.name)
                 FROM public.profile_interests pin
                 JOIN public.interests i ON i.id = pin.interest_id
                WHERE pin.profile_id = p.id
           ), '{}'::TEXT[]) AS interests,
           v_remaining AS sparks_remaining,
           v_unlimited AS unlimited_sparks
      FROM public.profiles p
     WHERE p.id != v_uid
       AND p.onboarding_completed = TRUE
       AND p.is_suspended = FALSE
       AND COALESCE(p.is_deactivated, FALSE) = FALSE
       -- Exclude users blocked either direction
       AND NOT EXISTS (
           SELECT 1 FROM public.blocks b
            WHERE (b.blocker_id = v_uid AND b.blocked_id = p.id)
               OR (b.blocker_id = p.id AND b.blocked_id = v_uid)
       )
       -- Exclude already acted-on profiles
       AND NOT EXISTS (
           SELECT 1 FROM public.profile_sparks ps
            WHERE ps.sender_id = v_uid
              AND ps.receiver_id = p.id
       )
       -- Attraction preference matching
       AND (
           v_my_interested IN ('everyone', 'friends_only')
           OR (v_my_interested = 'women' AND p.gender = 'woman')
           OR (v_my_interested = 'men' AND p.gender = 'man')
       )
       -- Reciprocal comfort check if caller has declared a binary gender
       AND (
           v_my_interested = 'friends_only'
           OR v_my_gender IS NULL
           OR v_my_gender NOT IN ('man', 'woman')
           OR p.interested_in = 'everyone'
           OR (p.interested_in = 'women' AND v_my_gender = 'woman')
           OR (p.interested_in = 'men' AND v_my_gender = 'man')
       )
     ORDER BY
       (CASE WHEN v_my_city != '' AND LOWER(COALESCE(p.city, '')) = LOWER(v_my_city) THEN 0 ELSE 1 END) ASC,
       (CASE WHEN COALESCE(p.avatar_url, '') != '' THEN 0 ELSE 1 END) ASC,
       p.is_verified DESC,
       p.updated_at DESC
     LIMIT GREATEST(1, LEAST(COALESCE(p_limit, 15), 30));
END;
$$;

REVOKE ALL ON FUNCTION public.get_daily_sparks_deck(INTEGER) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_daily_sparks_deck(INTEGER) TO authenticated;

CREATE OR REPLACE FUNCTION public.send_profile_spark(
    p_receiver_id   UUID,
    p_action        TEXT DEFAULT 'spark',
    p_experience_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid            UUID := auth.uid();
    v_action         TEXT := LOWER(TRIM(COALESCE(p_action, 'spark')));
    v_unlimited      BOOLEAN := FALSE;
    v_sent_24h       INTEGER := 0;
    v_remaining      INTEGER := 5;
    v_is_mutual      BOOLEAN := FALSE;
    v_user_a         UUID;
    v_user_b         UUID;
    v_conn_id        UUID;
    v_conv_id        UUID;
    v_partner_name   TEXT := '';
    v_partner_avatar TEXT := '';
    v_my_name        TEXT := 'Someone nearby';
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    IF p_receiver_id = v_uid THEN
        RAISE EXCEPTION 'You cannot spark yourself.';
    END IF;

    IF v_action NOT IN ('spark', 'pass') THEN
        RAISE EXCEPTION 'Invalid spark action.';
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.user_entitlements ue
         WHERE ue.user_id = v_uid
           AND ue.plan_tier = 'plus'
           AND (ue.plus_expires_at IS NULL OR ue.plus_expires_at > now())
    ) OR EXISTS (
        SELECT 1 FROM public.user_pass_credits upc
         WHERE upc.user_id = v_uid
           AND upc.feature_key = 'unlimited_sparks'
           AND upc.credits_remaining > 0
    ) INTO v_unlimited;

    SELECT COALESCE(COUNT(*), 0)::INTEGER
      INTO v_sent_24h
      FROM public.profile_sparks ps
     WHERE ps.sender_id = v_uid
       AND ps.action = 'spark'
       AND ps.created_at >= now() - INTERVAL '24 hours';

    IF v_action = 'spark' AND NOT v_unlimited AND v_sent_24h >= 5 THEN
        RAISE EXCEPTION 'DAILY_SPARK_LIMIT_REACHED';
    END IF;

    INSERT INTO public.profile_sparks (sender_id, receiver_id, action, invite_experience_id)
    VALUES (v_uid, p_receiver_id, v_action, p_experience_id)
    ON CONFLICT (sender_id, receiver_id) DO UPDATE
       SET action               = EXCLUDED.action,
           invite_experience_id = COALESCE(EXCLUDED.invite_experience_id, public.profile_sparks.invite_experience_id),
           created_at           = now();

    SELECT COALESCE(display_name, ''), COALESCE(avatar_url, '')
      INTO v_partner_name, v_partner_avatar
      FROM public.profiles
     WHERE id = p_receiver_id;

    IF v_action = 'spark' THEN
        SELECT EXISTS (
            SELECT 1 FROM public.profile_sparks ps
             WHERE ps.sender_id = p_receiver_id
               AND ps.receiver_id = v_uid
               AND ps.action = 'spark'
        ) INTO v_is_mutual;

        SELECT COALESCE(display_name, 'Someone nearby')
          INTO v_my_name
          FROM public.profiles
         WHERE id = v_uid;

        IF v_is_mutual THEN
            v_user_a := LEAST(v_uid, p_receiver_id);
            v_user_b := GREATEST(v_uid, p_receiver_id);

            INSERT INTO public.connections (user_a_id, user_b_id, connection_type, experience_id)
            VALUES (v_user_a, v_user_b, 'explore_dating', p_experience_id)
            ON CONFLICT (user_a_id, user_b_id) DO UPDATE
               SET connection_type = 'explore_dating'
            RETURNING id INTO v_conn_id;

            SELECT c.id INTO v_conv_id
              FROM public.conversations c
             WHERE c.connection_id = v_conn_id
             LIMIT 1;

            IF v_conv_id IS NULL THEN
                INSERT INTO public.conversations (connection_id, type)
                VALUES (v_conn_id, 'direct')
                RETURNING id INTO v_conv_id;

                INSERT INTO public.conversation_members (conversation_id, user_id)
                VALUES (v_conv_id, v_uid), (v_conv_id, p_receiver_id)
                ON CONFLICT DO NOTHING;
            END IF;

            INSERT INTO public.app_notifications (user_id, type, title, message, body, connection_id)
            VALUES (
                p_receiver_id,
                'mutual_spark',
                'New Mutual Spark! ✨',
                'You and ' || v_my_name || ' sparked each other! Say hi and pick a meetup spot.',
                'You and ' || v_my_name || ' sparked each other! Say hi and pick a meetup spot.',
                v_conn_id
            );
        ELSE
            INSERT INTO public.app_notifications (user_id, type, title, message, body)
            VALUES (
                p_receiver_id,
                'incoming_spark',
                'Someone sent you a Spark ✨',
                'Someone nearby wants to connect! Open Daily Sparks to see who.',
                'Someone nearby wants to connect! Open Daily Sparks to see who.'
            );
        END IF;

        v_sent_24h := v_sent_24h + 1;
    END IF;

    v_remaining := CASE WHEN v_unlimited THEN 999 ELSE GREATEST(0, 5 - v_sent_24h) END;

    RETURN jsonb_build_object(
        'success', TRUE,
        'action', v_action,
        'mutual', v_is_mutual,
        'connection_id', v_conn_id,
        'conversation_id', v_conv_id,
        'partner_id', p_receiver_id,
        'partner_name', v_partner_name,
        'partner_avatar', v_partner_avatar,
        'sparks_remaining', v_remaining
    );
END;
$$;

REVOKE ALL ON FUNCTION public.send_profile_spark(UUID, TEXT, UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.send_profile_spark(UUID, TEXT, UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_incoming_sparks()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid      UUID := auth.uid();
    v_unlocked BOOLEAN := FALSE;
    v_items    JSONB := '[]'::jsonb;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.user_entitlements ue
         WHERE ue.user_id = v_uid
           AND ue.plan_tier = 'plus'
           AND (ue.plus_expires_at IS NULL OR ue.plus_expires_at > now())
    ) OR EXISTS (
        SELECT 1 FROM public.user_pass_credits upc
         WHERE upc.user_id = v_uid
           AND upc.feature_key = 'see_who_sparked'
           AND upc.credits_remaining > 0
    ) INTO v_unlocked;

    SELECT COALESCE(jsonb_agg(item ORDER BY created_at DESC), '[]'::jsonb)
      INTO v_items
      FROM (
          SELECT ps.created_at,
                 jsonb_build_object(
                     'sender_id', ps.sender_id,
                     'display_name', CASE WHEN v_unlocked THEN p.display_name ELSE 'Secret Admirer' END,
                     'avatar_url', CASE WHEN v_unlocked THEN COALESCE(p.avatar_url, '') ELSE '' END,
                     'bio', CASE WHEN v_unlocked THEN COALESCE(p.bio, '') ELSE 'Unlock to see their profile & invite' END,
                     'city', COALESCE(p.city, ''),
                     'gender', p.gender,
                     'is_verified', p.is_verified,
                     'created_at', ps.created_at
                 ) AS item
            FROM public.profile_sparks ps
            JOIN public.profiles p ON p.id = ps.sender_id
           WHERE ps.receiver_id = v_uid
             AND ps.action = 'spark'
             AND NOT EXISTS (
                 SELECT 1 FROM public.profile_sparks back
                  WHERE back.sender_id = v_uid
                    AND back.receiver_id = ps.sender_id
             )
             AND NOT EXISTS (
                 SELECT 1 FROM public.blocks b
                  WHERE (b.blocker_id = v_uid AND b.blocked_id = ps.sender_id)
                     OR (b.blocker_id = ps.sender_id AND b.blocked_id = v_uid)
             )
      ) sub;

    RETURN jsonb_build_object(
        'unlocked', v_unlocked,
        'count', jsonb_array_length(v_items),
        'items', v_items
    );
END;
$$;

REVOKE ALL ON FUNCTION public.get_incoming_sparks() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_incoming_sparks() TO authenticated;

-- ----------------------------------------------------------------------------
-- 5. Backfill Default Genders & Balanced Mix Circles on Existing Sample Data
-- ----------------------------------------------------------------------------
UPDATE public.profiles
   SET gender = COALESCE(gender, 'woman'),
       interested_in = CASE WHEN interested_in = 'everyone' THEN 'men' ELSE interested_in END,
       avatar_url = COALESCE(NULLIF(avatar_url, ''), 'assets/images/priya_avatar.png')
 WHERE id = 'e1111111-2222-3333-4444-555555555555';

UPDATE public.profiles
   SET gender = COALESCE(gender, 'woman'),
       interested_in = CASE WHEN interested_in = 'everyone' THEN 'men' ELSE interested_in END,
       avatar_url = COALESCE(NULLIF(avatar_url, ''), 'assets/images/aditi_avatar.png')
 WHERE id IN ('45bdb34d-ec10-49c4-a2b4-60e3a284ea46', '0068ed8e-64ee-4f8d-a3d4-fc8c339ba49c', '2d7e163e-e53a-4f9c-99e4-933c12b5058b');

UPDATE public.profiles
   SET gender = COALESCE(gender, 'woman'),
       interested_in = CASE WHEN interested_in = 'everyone' THEN 'men' ELSE interested_in END,
       avatar_url = COALESCE(NULLIF(avatar_url, ''), 'assets/images/sneha_avatar.png')
 WHERE id = 'c4e8c055-8829-49b8-854f-163843100ecd';

UPDATE public.profiles
   SET gender = COALESCE(gender, 'man'),
       interested_in = CASE WHEN interested_in = 'everyone' THEN 'women' ELSE interested_in END,
       avatar_url = COALESCE(NULLIF(avatar_url, ''), 'assets/images/rohan_avatar.png')
 WHERE id IN ('f93af9c8-841d-4b7d-9a63-f3923047c29a', '17d33c76-182d-43ed-8ab4-34688549e94a', 'f142d4c5-eabb-4152-82a2-ddca7432642c');

UPDATE public.experiences
   SET is_gender_balanced = TRUE
 WHERE id IN (
     'a1111111-1111-4111-8111-111111111101',
     'a1111111-1111-4111-8111-111111111103',
     'a1111111-1111-4111-8111-111111111104'
 );
