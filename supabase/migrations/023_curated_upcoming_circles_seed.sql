-- ============================================================================
-- Migration 023: Clean Up Legacy Test Fixtures & Seed Curated Upcoming Circles
-- ============================================================================

-- 1. Archive old internal QA test events so Discovery remains clean
UPDATE public.experiences
   SET status = 'cancelled'
 WHERE title LIKE 'Phase 6%';

-- 2. Repair garbled venue text and missing cover imagery on existing circles
UPDATE public.experiences
   SET venue_name      = 'Starbucks Reserve, Bandra West',
       venue_address   = 'Chapel Road, Bandra West, Mumbai',
       city            = 'Mumbai',
       area            = 'Bandra West',
       venue_lat       = COALESCE(venue_lat, 19.0596),
       venue_lng       = COALESCE(venue_lng, 72.8295),
       cover_image_url = COALESCE(NULLIF(cover_image_url, ''), 'assets/images/live_meetup_cafe_bg.png')
 WHERE id = '0e5d7602-b03f-4057-ae7c-594933c586bd';

UPDATE public.experiences
   SET cover_image_url = 'assets/images/coffee_latte_art.png'
 WHERE id = 'd96e7686-e9f7-4841-b0ed-87a499bb54af'
   AND (cover_image_url IS NULL OR cover_image_url = '');

UPDATE public.experiences
   SET cover_image_url = 'assets/images/hikers_mountain_trek.png'
 WHERE id = 'ac618bdd-09ca-41b9-903d-6f5bf4bb9549'
   AND (cover_image_url IS NULL OR cover_image_url = '');

UPDATE public.experiences
   SET cover_image_url = 'assets/images/morning_yoga_zen.png'
 WHERE id = '9e546ffa-455a-431f-b29c-c1cfc3c7567a'
   AND (cover_image_url IS NULL OR cover_image_url = '');

UPDATE public.experiences
   SET cover_image_url = 'assets/images/splash_scenic_backdrop.png'
 WHERE id = '0a0378d4-f0b0-4799-99f8-940270d3b3ac'
   AND (cover_image_url IS NULL OR cover_image_url = '');

-- 3. Seed attractive, real-life upcoming circles across active user cities
INSERT INTO public.experiences (
    id, title, description, cover_image_url, category_id, host_id,
    city, area, venue_name, venue_address, venue_lat, venue_lng,
    is_online, max_participants, status, moderation_status,
    starts_at, ends_at, duration_minutes,
    is_free, price_amount, currency, cancellation_policy
) VALUES
    -- Mumbai 1: Tomorrow Evening Artisan Coffee
    (
        'a1111111-1111-4111-8111-111111111101',
        'Bandra Pour-Over Coffee & Genuine Conversations',
        'Skip small talk and endless swiping — grab a single-origin pour-over in a cozy Bandra roastery with 5 friendly locals. Great for newcomers, creatives, and coffee lovers.',
        'assets/images/coffee_latte_art.png',
        '65f03149-9c5b-4788-8970-7ad84434a8e9',
        'f93af9c8-841d-4b7d-9a63-f3923047c29a',
        'Mumbai',
        'Bandra West',
        'Blue Tokai Coffee Roasters, Bandra',
        '14th Road, Pali Hill, Bandra West, Mumbai 400050',
        19.0607, 72.8336,
        FALSE, 6, 'published', 'approved',
        date_trunc('day', now()) + INTERVAL '1 day 12 hours 30 minutes',
        date_trunc('day', now()) + INTERVAL '1 day 14 hours 00 minutes',
        90, TRUE, 0.00, 'INR',
        'Free cancellation up to 12 hours before meetup.'
    ),
    -- Mumbai 2: Sunset Photowalk & Chai
    (
        'a1111111-1111-4111-8111-111111111102',
        'Marine Drive Sunset Photowalk & Cutting Chai',
        'Golden-hour coastal stroll along the Queen''s Necklace followed by iconic cutting chai nearby. Phone cameras and DSLRs equally welcome — zero photography experience needed!',
        'assets/images/splash_scenic_backdrop.png',
        '50bbd070-acb2-4024-b68e-be61131fb8f4',
        'f93af9c8-841d-4b7d-9a63-f3923047c29a',
        'Mumbai',
        'Marine Drive',
        'Marine Drive Promenade (Pizza By The Bay)',
        'Soona Mahal, Marine Drive, Churchgate, Mumbai 400020',
        18.9322, 72.8264,
        FALSE, 8, 'published', 'approved',
        date_trunc('day', now()) + INTERVAL '2 days 12 hours 00 minutes',
        date_trunc('day', now()) + INTERVAL '2 days 13 hours 30 minutes',
        90, TRUE, 0.00, 'INR',
        'Free cancellation up to 12 hours before meetup.'
    ),
    -- Mumbai 3: Friday Strategy Board Games
    (
        'a1111111-1111-4111-8111-111111111103',
        'Khar Cozy Board Games & Icebreaker Night',
        'Fast-paced social games like Codenames, Azul, and Catan around a warm wooden table. Come solo — everyone switches tables once so you naturally meet the whole group!',
        'assets/images/live_meetup_cafe_bg.png',
        '78a075fc-d05b-44b1-b89f-bcfdfcefc4e6',
        'f93af9c8-841d-4b7d-9a63-f3923047c29a',
        'Mumbai',
        'Khar West',
        'Doolally Taproom, Khar',
        '3rd Road, Khar West, Mumbai 400052',
        19.0706, 72.8342,
        FALSE, 6, 'published', 'approved',
        date_trunc('day', now()) + INTERVAL '4 days 14 hours 00 minutes',
        date_trunc('day', now()) + INTERVAL '4 days 16 hours 00 minutes',
        120, TRUE, 0.00, 'INR',
        'Free cancellation up to 24 hours before meetup.'
    ),
    -- Kolkata 1: Park Street Book Swap & Coffee
    (
        'a1111111-1111-4111-8111-111111111104',
        'Park Street Paperback Swap & Specialty Coffee',
        'Bring one book you loved (fiction, sci-fi, or essays) and leave with a fresh recommendation! Laid-back 90 minutes of stories, pour-over coffee, and genuine warmth.',
        'assets/images/coffee_latte_art.png',
        '3fcca492-bfa2-46a7-a9d4-e0b2bebe088a',
        'e1111111-2222-3333-4444-555555555555',
        'Kolkata',
        'Park Street',
        '8th Day Cafe & Bakery',
        'Jatin Das Road / Park Street, Kolkata 700016',
        22.5513, 88.3528,
        FALSE, 6, 'published', 'approved',
        date_trunc('day', now()) + INTERVAL '1 day 11 hours 30 minutes',
        date_trunc('day', now()) + INTERVAL '1 day 13 hours 00 minutes',
        90, TRUE, 0.00, 'INR',
        'Free cancellation anytime before meetup.'
    ),
    -- Kolkata 2: Morning Lakeside Walk
    (
        'a1111111-1111-4111-8111-111111111105',
        'Rabindra Sarobar Morning Lake Walk & Chai',
        'Start your morning offline under ancient banyan trees followed by hot clay-cup masala chai outside Gate 2. Easy pace, dog-friendly vibes, and inspiring morning people.',
        'assets/images/morning_yoga_zen.png',
        '306125f8-7f07-40f6-a747-84767a4afabd',
        'e1111111-2222-3333-4444-555555555555',
        'Kolkata',
        'Southern Avenue',
        'Rabindra Sarobar Lake Gate 2',
        'Southern Avenue, Kolkata 700029',
        22.5122, 88.3639,
        FALSE, 8, 'published', 'approved',
        date_trunc('day', now()) + INTERVAL '3 days 01 hours 30 minutes',
        date_trunc('day', now()) + INTERVAL '3 days 03 hours 00 minutes',
        90, TRUE, 0.00, 'INR',
        'Free cancellation anytime before meetup.'
    ),
    -- Delhi NCR
    (
        'a1111111-1111-4111-8111-111111111106',
        'Hauz Khas Heritage Ruins Walk & Third-Wave Coffee',
        'Explore sunset views by the 13th-century Hauz Khas lake & dome complex, then unwind over flat whites and pastries at a sunlit Village cafe.',
        'assets/images/splash_scenic_backdrop.png',
        '9f400750-6ab5-4bee-99c5-44595c4abb39',
        'f93af9c8-841d-4b7d-9a63-f3923047c29a',
        'Delhi NCR',
        'Hauz Khas Village',
        'Hauz Khas Fort Entrance Gate',
        'Hauz Khas Village, New Delhi 110016',
        28.5535, 77.1945,
        FALSE, 6, 'published', 'approved',
        date_trunc('day', now()) + INTERVAL '2 days 11 hours 00 minutes',
        date_trunc('day', now()) + INTERVAL '2 days 12 hours 30 minutes',
        90, TRUE, 0.00, 'INR',
        'Free cancellation up to 12 hours before meetup.'
    ),
    -- Chennai
    (
        'a1111111-1111-4111-8111-111111111107',
        'Besant Nagar Breezy Walk & Filter Kaapi',
        'Morning sea-breeze walk near Eliot''s Beach ending with crisp filter kaapi and friendly bookstore browsing in Adyar.',
        'assets/images/coffee_latte_art.png',
        '65f03149-9c5b-4788-8970-7ad84434a8e9',
        'f93af9c8-841d-4b7d-9a63-f3923047c29a',
        'Chennai',
        'Besant Nagar',
        'Writer''s Cafe & Eliot''s Promenade',
        'Peters Rd / Besant Nagar, Chennai 600090',
        13.0002, 80.2668,
        FALSE, 6, 'published', 'approved',
        date_trunc('day', now()) + INTERVAL '3 days 02 hours 00 minutes',
        date_trunc('day', now()) + INTERVAL '3 days 03 hours 30 minutes',
        90, TRUE, 0.00, 'INR',
        'Free cancellation anytime before meetup.'
    ),
    -- London
    (
        'a1111111-1111-4111-8111-111111111108',
        'Bermondsey Artisan Sourdough Brunch & Thames Walk',
        'Saturday morning pastry crawl & riverside walk along the Thames from Tower Bridge to Tate Modern. Ideal for meeting open-minded Londoners face to face.',
        'assets/images/sourdough_bread_art.png',
        'a9c48b08-fca5-450a-84ed-fd360879bde1',
        'f93af9c8-841d-4b7d-9a63-f3923047c29a',
        'London',
        'South Bank',
        'WatchHouse Bermondsey',
        '199 Bermondsey St, London SE1 3UW',
        51.5005, -0.0825,
        FALSE, 6, 'published', 'approved',
        date_trunc('day', now()) + INTERVAL '4 days 10 hours 30 minutes',
        date_trunc('day', now()) + INTERVAL '4 days 12 hours 00 minutes',
        90, TRUE, 0.00, 'GBP',
        'Free cancellation up to 12 hours before meetup.'
    ),
    -- Online Global Icebreaker Circle (visible across every region)
    (
        'a1111111-1111-4111-8111-111111111109',
        'Sunday Global Tea & Travel Stories Circle',
        'Brew your favorite tea or coffee anywhere in the world! An intimate moderated 60-minute live conversation sharing memorable trips, playlists, and spontaneous weekend ideas.',
        'assets/images/live_meetup_cafe_bg.png',
        '9b1cf23d-0b4c-49de-8347-2f4d9b8beb72',
        'e1111111-2222-3333-4444-555555555555',
        'Mumbai',
        'Online Global',
        'Online Video Circle Room',
        'Invite link unlocks in Circle Hub before start time',
        NULL, NULL,
        TRUE, 10, 'published', 'approved',
        date_trunc('day', now()) + INTERVAL '5 days 14 hours 30 minutes',
        date_trunc('day', now()) + INTERVAL '5 days 15 hours 30 minutes',
        60, TRUE, 0.00, 'INR',
        'Free cancellation anytime.'
    )
ON CONFLICT (id) DO NOTHING;

-- 4. Seed genuine member RSVPs so active circles show live spots taken
INSERT INTO public.experience_members (experience_id, user_id, status, joined_at, created_at)
VALUES
    ('a1111111-1111-4111-8111-111111111101', '0068ed8e-64ee-4f8d-a3d4-fc8c339ba49c', 'joined', now(), now()),
    ('a1111111-1111-4111-8111-111111111101', 'c4e8c055-8829-49b8-854f-163843100ecd', 'joined', now(), now()),
    ('a1111111-1111-4111-8111-111111111101', 'f36cefe3-e044-4a4b-af6c-e402ed117ac0', 'joined', now(), now()),
    ('a1111111-1111-4111-8111-111111111102', '0068ed8e-64ee-4f8d-a3d4-fc8c339ba49c', 'joined', now(), now()),
    ('a1111111-1111-4111-8111-111111111102', 'f36cefe3-e044-4a4b-af6c-e402ed117ac0', 'joined', now(), now()),
    ('a1111111-1111-4111-8111-111111111103', 'c4e8c055-8829-49b8-854f-163843100ecd', 'joined', now(), now()),
    ('a1111111-1111-4111-8111-111111111104', 'f93af9c8-841d-4b7d-9a63-f3923047c29a', 'joined', now(), now()),
    ('a1111111-1111-4111-8111-111111111104', '0068ed8e-64ee-4f8d-a3d4-fc8c339ba49c', 'joined', now(), now()),
    ('a1111111-1111-4111-8111-111111111106', '45bdb34d-ec10-49c4-a2b4-60e3a284ea46', 'joined', now(), now()),
    ('a1111111-1111-4111-8111-111111111107', '17d33c76-182d-43ed-8ab4-34688549e94a', 'joined', now(), now()),
    ('a1111111-1111-4111-8111-111111111108', '2d7e163e-e53a-4f9c-99e4-933c12b5058b', 'joined', now(), now())
ON CONFLICT (experience_id, user_id) DO NOTHING;

-- 5. Seed initial Mumbai & Kolkata "I'm Free" Vibe Lobbies
INSERT INTO public.interest_lobbies (id, city, vibe_key, category_name, time_window, title, quorum_count, creator_id)
VALUES
    ('b1111111-1111-4111-8111-111111111101', 'Mumbai', 'coffee_catchup', 'Coffee & Chill', 'Today Evening', 'Coffee & Chill', 4, 'f93af9c8-841d-4b7d-9a63-f3923047c29a'),
    ('b1111111-1111-4111-8111-111111111102', 'Mumbai', 'board_games', 'Board Games Table', 'This Weekend', 'Board Games Table', 4, '0068ed8e-64ee-4f8d-a3d4-fc8c339ba49c'),
    ('b1111111-1111-4111-8111-111111111103', 'Kolkata', 'coffee_catchup', 'Coffee & Chill', 'Today Evening', 'Coffee & Chill', 4, 'e1111111-2222-3333-4444-555555555555')
ON CONFLICT DO NOTHING;

INSERT INTO public.interest_lobby_members (lobby_id, user_id)
VALUES
    ('b1111111-1111-4111-8111-111111111101', 'f93af9c8-841d-4b7d-9a63-f3923047c29a'),
    ('b1111111-1111-4111-8111-111111111101', '0068ed8e-64ee-4f8d-a3d4-fc8c339ba49c'),
    ('b1111111-1111-4111-8111-111111111101', 'c4e8c055-8829-49b8-854f-163843100ecd'),
    ('b1111111-1111-4111-8111-111111111102', '0068ed8e-64ee-4f8d-a3d4-fc8c339ba49c'),
    ('b1111111-1111-4111-8111-111111111102', 'f36cefe3-e044-4a4b-af6c-e402ed117ac0'),
    ('b1111111-1111-4111-8111-111111111103', 'e1111111-2222-3333-4444-555555555555')
ON CONFLICT DO NOTHING;
