BEGIN;

-- The table may already exist from a manual run, without RLS.
CREATE TABLE IF NOT EXISTS public.employees (
  id bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  name text,
  email text,
  created_at timestamptz DEFAULT now()
);

ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.employees FROM PUBLIC, anon, authenticated;
REVOKE ALL ON SEQUENCE public.employees_id_seq FROM PUBLIC, anon, authenticated;

COMMIT;