BEGIN;

-- Platform staff is defined by the platform_staff table only; the profile flag is user-writable.
CREATE OR REPLACE FUNCTION public.app_current_user_is_platform_staff()
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$ SELECT public.is_platform_staff(auth.uid()); $$;

-- SECURITY INVOKER on purpose: current_user is anon/authenticated only for direct API writes.
-- SECURITY DEFINER functions and service_role keep full control.
CREATE OR REPLACE FUNCTION public.protect_users_profile_privileges()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'public'
AS $$
BEGIN
  IF current_user NOT IN ('anon', 'authenticated') THEN
    RETURN NEW;
  END IF;

  IF NEW.verification_status = 'none' THEN
    NEW.verification_status := 'unverified';
  END IF;

  IF TG_OP = 'INSERT' THEN
    NEW.platform_staff := false;
    NEW.is_admin := false;
    NEW.role := 'user';
    NEW.status := 'active';
    NEW.org_id := NULL;
    NEW.is_licensed_marketer := false;
    NEW.verified_at := NULL;
    NEW.nafath_verified := false;
    NEW.nafath_verified_at := NULL;
    NEW.nafath_data := NULL;
    IF NEW.verification_status NOT IN ('unverified', 'pending') THEN
      NEW.verification_status := 'unverified';
    END IF;
    RETURN NEW;
  END IF;

  NEW.platform_staff := OLD.platform_staff;
  NEW.is_admin := OLD.is_admin;
  NEW.role := OLD.role;
  NEW.org_id := OLD.org_id;
  NEW.is_licensed_marketer := OLD.is_licensed_marketer;
  NEW.verified_at := OLD.verified_at;
  NEW.nafath_verified := OLD.nafath_verified;
  NEW.nafath_verified_at := OLD.nafath_verified_at;
  NEW.nafath_data := OLD.nafath_data;

  -- The app may lock its own account after failed OTP attempts, never unlock it.
  IF NEW.status IS DISTINCT FROM OLD.status AND NEW.status <> 'locked' THEN
    NEW.status := OLD.status;
  END IF;

  IF NEW.verification_status IS DISTINCT FROM OLD.verification_status
     AND NEW.verification_status NOT IN ('unverified', 'pending') THEN
    NEW.verification_status := OLD.verification_status;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_00_protect_users_profile_privileges ON public.users_profiles;
CREATE TRIGGER trg_00_protect_users_profile_privileges
BEFORE INSERT OR UPDATE ON public.users_profiles
FOR EACH ROW EXECUTE FUNCTION public.protect_users_profile_privileges();

COMMIT;
