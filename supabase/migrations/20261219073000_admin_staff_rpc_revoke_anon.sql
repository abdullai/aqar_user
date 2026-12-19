-- إغلاق استدعاء دوال الإدارة عن دور الزائر.
-- الفحص داخل الدالة يبقى: auth.uid() ومشرف نشط في platform_staff قبل أي قراءة أو قطع جلسة.
-- المستخدم المسجّل غير المشرف يستطيع الاستدعاء ويُرفض برسالة staff_only بلا صفوف.

REVOKE ALL ON FUNCTION public.admin_list_login_audit(uuid, integer) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_list_login_audit(uuid, integer) FROM anon;
REVOKE ALL ON FUNCTION public.admin_force_logout_user(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_force_logout_user(uuid) FROM anon;

GRANT EXECUTE ON FUNCTION public.admin_list_login_audit(uuid, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_force_logout_user(uuid) TO authenticated;
