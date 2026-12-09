-- ============================================================================
-- Migration 026: Remote App Version Config for Play Store Update Prompts
--
-- Update the `android_release` row whenever a new version is published on
-- Google Play Store so users on older builds see the Update Available prompt.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.app_config (
    key        TEXT PRIMARY KEY,
    value      JSONB NOT NULL DEFAULT '{}'::jsonb,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.app_config ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public read app_config" ON public.app_config;
CREATE POLICY "Public read app_config"
    ON public.app_config
    FOR SELECT
    TO anon, authenticated
    USING (true);

INSERT INTO public.app_config (key, value)
VALUES (
    'android_release',
    jsonb_build_object(
        'latest_version', '1.2.0',
        'latest_build', 3,
        'force_update', false,
        'release_notes', 'Smoother Home discovery filters, native location enable popup, live chat notifications, app rating, and UI polish.',
        'store_url', 'https://play.google.com/store/apps/details?id=com.technorchid.melsava'
    )
)
ON CONFLICT (key) DO UPDATE
SET value = EXCLUDED.value,
    updated_at = now();
