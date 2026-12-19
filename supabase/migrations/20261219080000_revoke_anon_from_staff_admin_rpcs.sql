-- إغلاق تنفيذ دوال الإدارة عن الزائر.
-- المستخدم المسجّل يبقى. الفحص داخل كل دالة يرفض غير المالك أو غير المشرف قبل أي تعديل.

REVOKE ALL ON FUNCTION public.staff_review_photographer(uuid, boolean, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.staff_review_photographer(uuid, boolean, text) FROM anon;
GRANT EXECUTE ON FUNCTION public.staff_review_photographer(uuid, boolean, text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_delete_org_channel_post(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_delete_org_channel_post(uuid) FROM anon;
GRANT EXECUTE ON FUNCTION public.admin_delete_org_channel_post(uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_suspend_org_chat_member(uuid, uuid, integer, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_suspend_org_chat_member(uuid, uuid, integer, text) FROM anon;
GRANT EXECUTE ON FUNCTION public.admin_suspend_org_chat_member(uuid, uuid, integer, text) TO authenticated;

REVOKE ALL ON FUNCTION public.admin_unsuspend_org_chat_member(uuid, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_unsuspend_org_chat_member(uuid, uuid) FROM anon;
GRANT EXECUTE ON FUNCTION public.admin_unsuspend_org_chat_member(uuid, uuid) TO authenticated;
