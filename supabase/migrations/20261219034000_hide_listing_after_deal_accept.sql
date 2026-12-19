-- الموافقة على عرض لا تُخرج الإعلان من الرئيسية.
-- البطاقة تبقى لمن لم يقدّم، وتختفي فقط من رئيسية من قدّم عرضاً قائماً.
-- الإخفاء العام يحدث عند اكتمال البيع لا عند الموافقة.

DROP TRIGGER IF EXISTS trg_sync_listing_stage_after_deal_accept ON public.reservations;
DROP FUNCTION IF EXISTS public.sync_listing_stage_after_deal_accept();
