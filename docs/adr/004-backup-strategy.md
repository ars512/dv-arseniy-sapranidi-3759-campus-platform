# ADR-004: backup to S3 with CronJob, restore Job
Status: accepted

**Context.** Variant: schedule `1 1 * * *` UTC, retention 14 days.
**Decision.** A CronJob dumps MySQL (`mysqldump --single-transaction`) in an init container and uploads with the AWS CLI to a dedicated bucket; an S3 lifecycle rule expires objects after 14 days. A restore Job downloads the latest dump and loads it into a database.
**Consequences.** Only MySQL is backed up; ClickHouse holds secondary analytics events and is not backed up (accepted limitation). RPO is 24 h, RTO minutes. Restore was proven end to end (`docs/evidence/03-*`). Dumps are logical, so large datasets would need a different approach.
