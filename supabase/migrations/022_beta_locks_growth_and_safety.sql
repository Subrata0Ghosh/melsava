-- ============================================================================
-- Migration 022: Closed-Beta Feature Locks, Entitlements, Map Coordinates,
--                Circle Group Chat, PIN Check-In, Bookmarks, Follows,
--                Interest Lobbies, Referrals & In-House Selfie Verification
--
-- Zero paid third-party dependencies. Safe and idempotent (IF NOT EXISTS).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Location Coordinates on public.experiences + Block Enforcement on Join
-- ----------------------------------------------------------------------------
ALTER TABLE public.experiences
    ADD COLUMN IF NOT EXISTS venue_lat DOUBLE PRECISION DEFAULT NULL,
    ADD COLUMN IF NOT EXISTS venue_lng DOUBLE PRECISION DEFAULT NULL,
    ADD COLUMN IF NOT EXISTS checkin_pin TEXT DEFAULT NULL,
    ADD COLUMN IF NOT EXISTS is_boosted BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS boosted_until TIMESTAMPTZ DEFAULT NULL;

-- Harden join_experience to enforce user_blocks and moderation_status
CREATE OR REPLACE FUNCTION public.join_experience(
    p_experience_id UUID
)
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
    v_exp_status            public.experience_status;
    v_mod_status            TEXT;
    v_host_id               UUID;
    v_starts_at             TIMESTAMPTZ;
    v_max_participants      INTEGER;
    v_existing_status       public.member_status;
    v_current_joined        INTEGER := 0;
    v_new_status            public.member_status;
    v_waitlist_count        INTEGER := 0;
    v_now                   TIMESTAMPTZ := now();
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Please sign in to join an experience.';
    END IF;

    SELECT p.onboarding_completed, p.is_suspended, COALESCE(pp.age_verified, FALSE)
      INTO v_onboarding_completed, v_is_suspended, v_age_verified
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

    SELECT status, COALESCE(moderation_status, 'approved'), host_id, starts_at, max_participants
      INTO v_exp_status, v_mod_status, v_host_id, v_starts_at, v_max_participants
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

    -- Safety: Prevent joining if blocked in either direction with the host or any joined attendee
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
    ELSE
        v_new_status := 'waitlisted';
    END IF;

    INSERT INTO public.experience_members (
        experience_id, user_id, status, joined_at, created_at
    )
    VALUES (
        p_experience_id, v_uid, v_new_status, v_now, v_now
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

-- ----------------------------------------------------------------------------
-- 2. Locked Pay & Use + MELSAVA+ Entitlements System (Closed Beta Ready)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.feature_gates (
    feature_key         TEXT PRIMARY KEY,
    title               TEXT NOT NULL,
    description         TEXT NOT NULL,
    gate_type           TEXT NOT NULL CHECK (gate_type IN ('free', 'plus', 'pass')),
    beta_mode           TEXT NOT NULL DEFAULT 'beta_free_claim'
        CHECK (beta_mode IN ('free', 'beta_free_claim', 'locked')),
    pass_price_inr      INTEGER NOT NULL DEFAULT 49,
    pass_price_usd      NUMERIC(6,2) NOT NULL DEFAULT 0.99,
    plus_included       BOOLEAN NOT NULL DEFAULT TRUE,
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.feature_gates ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "feature_gates_select_all" ON public.feature_gates;
CREATE POLICY "feature_gates_select_all"
    ON public.feature_gates FOR SELECT
    USING (TRUE);

INSERT INTO public.feature_gates (
    feature_key, title, description, gate_type, beta_mode, pass_price_inr, pass_price_usd, plus_included
) VALUES
    ('ghost_mode', 'Incognito Ghost Mode', 'Browse experiences privately without appearing on local activity radars.', 'plus', 'beta_free_claim', 99, 1.99, TRUE),
    ('passport_city', 'Worldwide Passport', 'Switch your discovery city to any destination worldwide before traveling.', 'plus', 'beta_free_claim', 99, 1.99, TRUE),
    ('priority_waitlist', 'Priority Waitlist Jump', 'Move ahead in full-circle waitlists and get instant spot alerts.', 'pass', 'beta_free_claim', 49, 0.99, TRUE),
    ('circle_boost', 'Boost Your Circle', 'Highlight your hosted circle in Trending & notify matching locals.', 'pass', 'beta_free_claim', 79, 1.49, TRUE),
    ('recurring_circles', 'Recurring Weekly Circles', 'Schedule automatic weekly or bi-weekly recurring community meetups.', 'plus', 'beta_free_claim', 149, 2.99, TRUE),
    ('friend_plus_one', '+1 Bring a Friend Pass', 'Reserve two adjacent spots and invite a friend to join with one link.', 'pass', 'beta_free_claim', 49, 0.99, TRUE),
    ('unlimited_rsvps', 'Unlimited Active RSVPs', 'Hold more than 2 upcoming circle reservations simultaneously.', 'plus', 'beta_free_claim', 79, 1.49, TRUE)
ON CONFLICT (feature_key) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.user_entitlements (
    user_id              UUID PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
    plan_tier            TEXT NOT NULL DEFAULT 'free' CHECK (plan_tier IN ('free', 'plus')),
    plus_expires_at      TIMESTAMPTZ DEFAULT NULL,
    beta_founder_granted BOOLEAN NOT NULL DEFAULT FALSE,
    updated_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.user_entitlements ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "user_entitlements_select_own" ON public.user_entitlements;
CREATE POLICY "user_entitlements_select_own"
    ON public.user_entitlements FOR SELECT
    USING (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS public.user_pass_credits (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id           UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    feature_key       TEXT NOT NULL REFERENCES public.feature_gates(feature_key) ON DELETE CASCADE,
    credits_remaining INTEGER NOT NULL DEFAULT 0 CHECK (credits_remaining >= 0),
    is_beta_claimed   BOOLEAN NOT NULL DEFAULT FALSE,
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, feature_key)
);

ALTER TABLE public.user_pass_credits ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "user_pass_credits_select_own" ON public.user_pass_credits;
CREATE POLICY "user_pass_credits_select_own"
    ON public.user_pass_credits FOR SELECT
    USING (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS public.payment_transactions (
    id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id            UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    provider           TEXT NOT NULL CHECK (provider IN ('play_billing', 'app_store', 'razorpay', 'stripe', 'beta_claim')),
    product_key        TEXT NOT NULL,
    amount             NUMERIC(10,2) NOT NULL DEFAULT 0.00,
    currency           TEXT NOT NULL DEFAULT 'INR',
    external_ref       TEXT,
    status             TEXT NOT NULL DEFAULT 'completed' CHECK (status IN ('pending', 'completed', 'failed', 'refunded')),
    created_at         TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.payment_transactions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "payment_transactions_select_own" ON public.payment_transactions;
CREATE POLICY "payment_transactions_select_own"
    ON public.payment_transactions FOR SELECT
    USING (auth.uid() = user_id);

CREATE OR REPLACE FUNCTION public.get_my_entitlements()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid  UUID := auth.uid();
    v_ent  RECORD;
    v_gates JSONB;
    v_credits JSONB;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT plan_tier, plus_expires_at, beta_founder_granted
      INTO v_ent
      FROM public.user_entitlements
     WHERE user_id = v_uid;

    SELECT COALESCE(jsonb_agg(to_jsonb(fg)), '[]'::jsonb)
      INTO v_gates
      FROM public.feature_gates fg;

    SELECT COALESCE(jsonb_object_agg(feature_key, credits_remaining), '{}'::jsonb)
      INTO v_credits
      FROM public.user_pass_credits
     WHERE user_id = v_uid;

    RETURN jsonb_build_object(
        'plan_tier', COALESCE(v_ent.plan_tier, 'free'),
        'plus_active', (
            COALESCE(v_ent.plan_tier, 'free') = 'plus'
            AND (v_ent.plus_expires_at IS NULL OR v_ent.plus_expires_at > now())
        ),
        'beta_founder_granted', COALESCE(v_ent.beta_founder_granted, FALSE),
        'pass_credits', COALESCE(v_credits, '{}'::jsonb),
        'feature_gates', COALESCE(v_gates, '[]'::jsonb)
    );
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_entitlements() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_my_entitlements() TO authenticated;

CREATE OR REPLACE FUNCTION public.claim_beta_pass(p_feature_key TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid  UUID := auth.uid();
    v_gate RECORD;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT * INTO v_gate
      FROM public.feature_gates
     WHERE feature_key = p_feature_key;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Unknown feature key.';
    END IF;

    IF v_gate.beta_mode = 'locked' THEN
        RAISE EXCEPTION 'This feature unlocks at public launch.';
    END IF;

    IF p_feature_key = 'melsava_plus_beta' OR v_gate.gate_type = 'plus' THEN
        INSERT INTO public.user_pass_credits (user_id, feature_key, credits_remaining, is_beta_claimed, updated_at)
        VALUES (v_uid, p_feature_key, 3, TRUE, now())
        ON CONFLICT (user_id, feature_key) DO UPDATE
           SET credits_remaining = GREATEST(public.user_pass_credits.credits_remaining, 3),
               is_beta_claimed   = TRUE,
               updated_at        = now();
    ELSE
        INSERT INTO public.user_pass_credits (user_id, feature_key, credits_remaining, is_beta_claimed, updated_at)
        VALUES (v_uid, p_feature_key, 2, TRUE, now())
        ON CONFLICT (user_id, feature_key) DO UPDATE
           SET credits_remaining = GREATEST(public.user_pass_credits.credits_remaining, 2),
               is_beta_claimed   = TRUE,
               updated_at        = now();
    END IF;

    INSERT INTO public.payment_transactions (user_id, provider, product_key, amount, currency, status)
    VALUES (v_uid, 'beta_claim', p_feature_key, 0.00, 'INR', 'completed');

    RETURN public.get_my_entitlements();
END;
$$;

REVOKE ALL ON FUNCTION public.claim_beta_pass(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.claim_beta_pass(TEXT) TO authenticated;

-- ----------------------------------------------------------------------------
-- 3. Persistent Bookmarks & Host Follows
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.user_bookmarks (
    user_id       UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    experience_id UUID NOT NULL REFERENCES public.experiences(id) ON DELETE CASCADE,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, experience_id)
);

ALTER TABLE public.user_bookmarks ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "user_bookmarks_own" ON public.user_bookmarks;
CREATE POLICY "user_bookmarks_own"
    ON public.user_bookmarks FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS public.host_follows (
    follower_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    host_id     UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (follower_id, host_id),
    CONSTRAINT chk_no_self_follow CHECK (follower_id != host_id)
);

ALTER TABLE public.host_follows ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "host_follows_select_all" ON public.host_follows;
CREATE POLICY "host_follows_select_all"
    ON public.host_follows FOR SELECT
    USING (TRUE);

DROP POLICY IF EXISTS "host_follows_mutate_own" ON public.host_follows;
CREATE POLICY "host_follows_mutate_own"
    ON public.host_follows FOR ALL
    USING (auth.uid() = follower_id)
    WITH CHECK (auth.uid() = follower_id);

-- ----------------------------------------------------------------------------
-- 4. Time-Boxed Pre-Meetup Circle Group Chat + 4-Digit PIN Check-In
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.circle_messages (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    experience_id UUID NOT NULL REFERENCES public.experiences(id) ON DELETE CASCADE,
    sender_id     UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    content       TEXT NOT NULL CHECK (char_length(TRIM(content)) BETWEEN 1 AND 500),
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_circle_messages_exp_created
    ON public.circle_messages(experience_id, created_at ASC);

ALTER TABLE public.circle_messages ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "circle_messages_select_members" ON public.circle_messages;
CREATE POLICY "circle_messages_select_members"
    ON public.circle_messages FOR SELECT
    USING (
        public.is_experience_host(experience_id)
        OR public.is_experience_member(experience_id)
    );

DROP POLICY IF EXISTS "circle_messages_insert_members" ON public.circle_messages;
CREATE POLICY "circle_messages_insert_members"
    ON public.circle_messages FOR INSERT
    WITH CHECK (
        auth.uid() = sender_id
        AND (
            public.is_experience_host(experience_id)
            OR public.is_experience_member(experience_id)
        )
    );

CREATE OR REPLACE FUNCTION public.get_circle_messages(p_experience_id UUID)
RETURNS TABLE (
    message_id    UUID,
    sender_id     UUID,
    sender_name   TEXT,
    sender_avatar TEXT,
    content       TEXT,
    created_at    TIMESTAMPTZ,
    is_me         BOOLEAN
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid UUID := auth.uid();
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;
    IF NOT (public.is_experience_host(p_experience_id) OR public.is_experience_member(p_experience_id)) THEN
        RAISE EXCEPTION 'Only confirmed participants can view Circle Chat.';
    END IF;

    RETURN QUERY
    SELECT cm.id,
           cm.sender_id,
           COALESCE(p.display_name, 'Member'),
           COALESCE(p.avatar_url, ''),
           cm.content,
           cm.created_at,
           (cm.sender_id = v_uid)
      FROM public.circle_messages cm
      JOIN public.profiles p ON p.id = cm.sender_id
     WHERE cm.experience_id = p_experience_id
     ORDER BY cm.created_at ASC
     LIMIT 100;
END;
$$;

REVOKE ALL ON FUNCTION public.get_circle_messages(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_circle_messages(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.send_circle_message(p_experience_id UUID, p_content TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid   UUID := auth.uid();
    v_clean TEXT := TRIM(COALESCE(p_content, ''));
    v_id    UUID;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;
    IF char_length(v_clean) < 1 OR char_length(v_clean) > 500 THEN
        RAISE EXCEPTION 'Message must be between 1 and 500 characters.';
    END IF;
    IF NOT (public.is_experience_host(p_experience_id) OR public.is_experience_member(p_experience_id)) THEN
        RAISE EXCEPTION 'Only confirmed participants can send messages in Circle Chat.';
    END IF;

    INSERT INTO public.circle_messages (experience_id, sender_id, content)
    VALUES (p_experience_id, v_uid, v_clean)
    RETURNING id INTO v_id;

    RETURN jsonb_build_object('success', TRUE, 'message_id', v_id);
END;
$$;

REVOKE ALL ON FUNCTION public.send_circle_message(UUID, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.send_circle_message(UUID, TEXT) TO authenticated;

-- 4-digit PIN self check-in
CREATE OR REPLACE FUNCTION public.get_or_generate_checkin_pin(p_experience_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid UUID := auth.uid();
    v_pin TEXT;
    v_host UUID;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;
    SELECT host_id, checkin_pin INTO v_host, v_pin
      FROM public.experiences
     WHERE id = p_experience_id;

    IF v_host IS DISTINCT FROM v_uid THEN
        RAISE EXCEPTION 'Only the host can view or generate the check-in PIN.';
    END IF;

    IF v_pin IS NULL THEN
        v_pin := LPAD((FLOOR(RANDOM() * 9000) + 1000)::INT::TEXT, 4, '0');
        UPDATE public.experiences SET checkin_pin = v_pin WHERE id = p_experience_id;
    END IF;

    RETURN v_pin;
END;
$$;

REVOKE ALL ON FUNCTION public.get_or_generate_checkin_pin(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_or_generate_checkin_pin(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.checkin_experience_with_pin(p_experience_id UUID, p_pin TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid UUID := auth.uid();
    v_exp RECORD;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT id, checkin_pin, starts_at INTO v_exp
      FROM public.experiences
     WHERE id = p_experience_id
       FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Experience not found.';
    END IF;

    IF v_exp.checkin_pin IS NULL OR TRIM(p_pin) != v_exp.checkin_pin THEN
        RAISE EXCEPTION 'Invalid 4-digit check-in PIN. Ask your host for today''s code.';
    END IF;

    IF v_exp.starts_at > now() + INTERVAL '2 hours' THEN
        RAISE EXCEPTION 'Check-in opens 2 hours before the meetup starts.';
    END IF;

    UPDATE public.experience_members
       SET status = 'attended'
     WHERE experience_id = p_experience_id
       AND user_id = v_uid
       AND status IN ('joined', 'attended');

    IF NOT FOUND THEN
        RAISE EXCEPTION 'You must have a confirmed RSVP to check in.';
    END IF;

    RETURN jsonb_build_object('success', TRUE, 'status', 'attended');
END;
$$;

REVOKE ALL ON FUNCTION public.checkin_experience_with_pin(UUID, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.checkin_experience_with_pin(UUID, TEXT) TO authenticated;

-- ----------------------------------------------------------------------------
-- 5. Viral Growth: "I'm Free / Interest Lobbies", Referrals & Selfie Verification
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.interest_lobbies (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    city          TEXT NOT NULL,
    vibe_key      TEXT,
    category_name TEXT NOT NULL DEFAULT '',
    time_window   TEXT NOT NULL DEFAULT 'This Week',
    title         TEXT NOT NULL,
    quorum_count  INTEGER NOT NULL DEFAULT 4,
    creator_id    UUID DEFAULT auth.uid() REFERENCES public.profiles(id) ON DELETE CASCADE,
    expires_at    TIMESTAMPTZ NOT NULL DEFAULT (now() + INTERVAL '7 days'),
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.interest_lobbies
    ADD COLUMN IF NOT EXISTS vibe_key TEXT,
    ADD COLUMN IF NOT EXISTS quorum_count INTEGER NOT NULL DEFAULT 4;

CREATE UNIQUE INDEX IF NOT EXISTS idx_interest_lobbies_city_vibe
    ON public.interest_lobbies(LOWER(city), vibe_key)
    WHERE vibe_key IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.interest_lobby_members (
    lobby_id   UUID NOT NULL REFERENCES public.interest_lobbies(id) ON DELETE CASCADE,
    user_id    UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    joined_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (lobby_id, user_id)
);

ALTER TABLE public.interest_lobbies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.interest_lobby_members ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "lobbies_select_all" ON public.interest_lobbies;
CREATE POLICY "lobbies_select_all" ON public.interest_lobbies FOR SELECT USING (TRUE);

DROP POLICY IF EXISTS "lobbies_insert_own" ON public.interest_lobbies;
CREATE POLICY "lobbies_insert_own" ON public.interest_lobbies FOR INSERT WITH CHECK (auth.uid() = creator_id);

DROP POLICY IF EXISTS "lobby_members_select_all" ON public.interest_lobby_members;
CREATE POLICY "lobby_members_select_all" ON public.interest_lobby_members FOR SELECT USING (TRUE);

DROP POLICY IF EXISTS "lobby_members_mutate_own" ON public.interest_lobby_members;
CREATE POLICY "lobby_members_mutate_own" ON public.interest_lobby_members FOR ALL
    USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- Referrals
ALTER TABLE public.profiles
    ADD COLUMN IF NOT EXISTS referral_code TEXT UNIQUE;

CREATE TABLE IF NOT EXISTS public.referrals (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    referrer_id   UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    referred_id   UUID NOT NULL UNIQUE REFERENCES public.profiles(id) ON DELETE CASCADE,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.referrals ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "referrals_select_own" ON public.referrals;
CREATE POLICY "referrals_select_own" ON public.referrals FOR SELECT
    USING (auth.uid() = referrer_id OR auth.uid() = referred_id);

-- In-House Zero-Cost Selfie Verification Queue
CREATE TABLE IF NOT EXISTS public.selfie_verifications (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    selfie_url  TEXT NOT NULL,
    pose_prompt TEXT NOT NULL,
    status      TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
    reviewed_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    reviewed_at TIMESTAMPTZ DEFAULT NULL
);

ALTER TABLE public.selfie_verifications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "selfie_select_own_or_mod" ON public.selfie_verifications;
CREATE POLICY "selfie_select_own_or_mod" ON public.selfie_verifications FOR SELECT
    USING (auth.uid() = user_id OR public.is_moderator());

DROP POLICY IF EXISTS "selfie_insert_own" ON public.selfie_verifications;
CREATE POLICY "selfie_insert_own" ON public.selfie_verifications FOR INSERT
    WITH CHECK (auth.uid() = user_id);
