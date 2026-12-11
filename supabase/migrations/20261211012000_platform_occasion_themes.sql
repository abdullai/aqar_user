-- مظاهر المناسبات التي تنشرها إدارة المنصة وتظهر تحت «المظهر ← مخصص».

CREATE TABLE IF NOT EXISTS public.platform_occasion_themes (
  id text PRIMARY KEY,
  enabled boolean NOT NULL DEFAULT true,
  updated_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO public.platform_occasion_themes (id, enabled)
VALUES
  ('national_day', true),
  ('founding_day', true),
  ('flag_day', true),
  ('platform', true)
ON CONFLICT (id) DO NOTHING;

ALTER TABLE public.platform_occasion_themes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS platform_occasion_themes_read ON public.platform_occasion_themes;
CREATE POLICY platform_occasion_themes_read
  ON public.platform_occasion_themes
  FOR SELECT
  TO anon, authenticated
  USING (true);

DROP POLICY IF EXISTS platform_occasion_themes_staff_write ON public.platform_occasion_themes;
CREATE POLICY platform_occasion_themes_staff_write
  ON public.platform_occasion_themes
  FOR ALL
  TO authenticated
  USING (public.is_platform_staff(auth.uid()))
  WITH CHECK (public.is_platform_staff(auth.uid()));

GRANT SELECT ON public.platform_occasion_themes TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.platform_occasion_themes TO authenticated;
