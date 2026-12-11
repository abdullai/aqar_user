-- نشر مظهر المناسبة يتم يدوياً من الإدارة. الصفوف الأولية تبقى مخفية
-- حتى تُملأ أسماؤها وتُعلَّم منشورة.

ALTER TABLE public.platform_occasion_themes
  ADD COLUMN IF NOT EXISTS name_ar text,
  ADD COLUMN IF NOT EXISTS name_en text,
  ADD COLUMN IF NOT EXISTS detail_ar text,
  ADD COLUMN IF NOT EXISTS detail_en text,
  ADD COLUMN IF NOT EXISTS seed_hex text,
  ADD COLUMN IF NOT EXISTS image_url text,
  ADD COLUMN IF NOT EXISTS brightness text NOT NULL DEFAULT 'system',
  ADD COLUMN IF NOT EXISTS published boolean NOT NULL DEFAULT false;

UPDATE public.platform_occasion_themes
SET enabled = false,
    published = false
WHERE coalesce(name_ar, '') = '';
