# Personal variant

| Field | Value |
|---|---|
| theme | Alumni mentors |
| resource_prefix | dv-arseniy-sapranidi-3759 |
| vpc_cidr | 10.13.0.0/16 |
| db_engine | mysql |
| clickhouse_required | yes |
| cluster | managed-k8s-if-credits |
| logging_stack | loki-alloy |
| password_min_length | 14 |
| password_require_symbol | yes |
| hpa_cpu_target | 70 % |
| alert_error_rate_pct | 5 % |
| alert_p95_ms | 300 ms |
| backup_cron_utc | `1 1 * * *` |
| backup_retention_days | 14 |
