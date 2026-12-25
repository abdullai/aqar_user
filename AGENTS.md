# Project agent guidance

- Preserve existing user changes; inspect Git status before editing.
- Work in small, targeted batches. Run at most one heavy process at a time.
- If available memory is below 500 MB, stop heavy work and record progress.
- Do not delete historical migrations, expose secrets, or run real payments.
- Test database changes in a verified non-production environment first.
- Do not deploy production changes without verification and separate approval.
- See `docs/HANDOVER.md` and `docs/WORK_PROGRESS.md` before continuing subscription work.
- Use `docs/PROJECT_ACCEPTANCE_AR.md` as the standing checklist. Review the latest user overrides first. Record tested scope, unverified items and the next dependency in `docs/WORK_PROGRESS.md` after each batch.
