-- الإشعار الشخصي يُقرأ فقط لصاحب user_id.
-- إعلان الإدارة للجميع: user_id فارغ و data.audience = platform أو all.
-- سياسة username القديمة كانت تعرض صفوف حسابات أخرى إذا تطابق الاسم.

DROP POLICY IF EXISTS in_app_notifications_select_own_username ON public.in_app_notifications;
DROP POLICY IF EXISTS in_app_notifications_update_own_username ON public.in_app_notifications;
DROP POLICY IF EXISTS in_app_notifications_delete_own_username ON public.in_app_notifications;
DROP POLICY IF EXISTS "read own notifications" ON public.in_app_notifications;

DROP POLICY IF EXISTS in_app_notifications_select_own_uid ON public.in_app_notifications;
CREATE POLICY in_app_notifications_select_own_uid
  ON public.in_app_notifications
  FOR SELECT
  TO authenticated
  USING (
    user_id = auth.uid()
    OR (
      user_id IS NULL
      AND coalesce(data->>'audience', '') IN ('platform', 'all')
    )
  );

DROP POLICY IF EXISTS in_app_notifications_delete_own_uid ON public.in_app_notifications;
CREATE POLICY in_app_notifications_delete_own_uid
  ON public.in_app_notifications
  FOR DELETE
  TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS in_app_notifications_update_own_uid ON public.in_app_notifications;
CREATE POLICY in_app_notifications_update_own_uid
  ON public.in_app_notifications
  FOR UPDATE
  TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());
