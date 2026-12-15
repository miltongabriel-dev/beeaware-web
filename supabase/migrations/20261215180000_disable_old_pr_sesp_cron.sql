-- The PDF-based PrSespAdapter fails every week (memory limit 546). Paraná is
-- now imported by tools/pr_sesp_mortes via .github/workflows/pr-sesp-mortes.yml.
-- Pause the old job (kept, not deleted, so it can be re-enabled).
select cron.alter_job(job_id := jobid, active := false)
from cron.job where jobname = 'ingest-pr-sesp-weekly';
