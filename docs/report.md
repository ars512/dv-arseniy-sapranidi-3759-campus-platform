# CSS4003 · Final Project Report — My Service in Production

| | |
|---|---|
| Student | Arseniy Sapranidi, 3759 |
| Repository | https://github.com/ars512/dv-arseniy-sapranidi-3759-campus-platform |
| Final commit / tag | 8e4b2278dc9e4c926f621cdf25987affa182cc76 (tags v1.0.0 and v1.0.1) |
| Track | AWS Learner Lab (us-east-1) |
| Demo video | Recorded separately and attached to the submission together with this report; it covers the architecture, the live cluster, CI/CD, monitoring and the failure drills |
| Live URL (if still running) | http://23.22.39.249/ (stopped after the defence, see section 15) |

Evidence base: `docs/evidence/` in the repository (taken on the live cluster, files 01–16). Links below are relative to `https://github.com/ars512/dv-arseniy-sapranidi-3759-campus-platform/blob/main/`.

## 0. My variant

| Field | My value | Where it is applied |
|---|---|---|
| theme | Alumni mentors | `app/config.py` (APP_NAME), `docs/variant.md` |
| resource_prefix | dv-arseniy-sapranidi-3759 | `terraform/variables.tf`, every k8s object name |
| vpc_cidr | 10.13.0.0/16 | `terraform/variables.tf`, evidence 01 |
| db_engine | mysql | `k8s/db.yaml` (MySQL 8.4.6 StatefulSet), evidence 02 |
| clickhouse_required | yes | `k8s/db.yaml`, `app/analytics.py`, evidence 10 |
| cluster | managed-k8s-if-credits → k3s fallback (SCP blocks EKS) | `terraform/compute.tf`, ADR-001 |
| logging_stack | loki-alloy | `deploy/logging/`, evidence 04 |
| password_min_length | 14 | `app/security.py`, MySQL `validate_password.length`, `ops/check_password_policy.py` |
| password_require_symbol | yes | same; MySQL `special_char_count=1` |
| hpa_cpu_target | 70 % | `k8s/app.yaml`, evidence 06 |
| alert_error_rate_pct | 5 % | `deploy/monitoring/extra.yaml` CampusHighErrorRate, evidence 08 |
| alert_p95_ms | 300 ms | `deploy/monitoring/extra.yaml` CampusHighLatencyP95 |
| backup_cron_utc | `1 1 * * *` | `k8s/backup.yaml` |
| backup_retention_days | 14 | S3 lifecycle (`terraform/storage.tf`), ADR-004 |

## 1. Architecture

README diagram (Mermaid): `README.md`. Slide deck with the same diagram: `Презентация - Alumni mentors.pptx`.

Users reach Traefik (ingress) on the k3s server in the public subnet 10.13.1.0/24. The two agents, which run the app pods, MySQL and ClickHouse, sit in private subnets 10.13.11.0/24 and 10.13.12.0/24 and reach the internet only through a NAT gateway. Images come from ECR, secrets from SSM Parameter Store (via External Secrets with the EC2 instance role), attachments and backups go to S3, metrics to Prometheus/Grafana and logs to Loki through Alloy. CD runs on a self-hosted runner on the server. Public: only ports 80/443; 22 and 6443 are limited to the admin IP.

## 2. Linux operations

Scripts: `ops/backup.sh`, `ops/restore.sh`, `ops/healthcheck.sh`, `ops/bootstrap-cluster.sh`, `ops/rotate-app-password.sh`, `ops/set-secrets.sh`, `ops/install-runner.sh` (all shellcheck-clean in CI).
Schedule (`backup_cron_utc`): CronJob `k8s/backup.yaml`, `schedule: "1 1 * * *"`; manual run and restore in evidence 03.
VM bootstrap: user data templates in `terraform/templates/` (installs k3s server/agents with the generated token).
Evidence: `docs/evidence/03-backup-and-restore.txt`, `10-runtime-inventory.txt`.

## 3. Git workflow

Branch protection on `main`: pull request required, 7 required status checks (gitleaks, iac-scan, image-scan, password-policy, pip-audit, terraform, test), branch must be up to date (strict), no force-push.
PRs: 19 pull requests, all merged through CI: https://github.com/ars512/dv-arseniy-sapranidi-3759-campus-platform/pulls?q=is%3Apr+is%3Aclosed
Releases: v0.1.0, v0.2.0, v1.0.0, v1.0.1 — https://github.com/ars512/dv-arseniy-sapranidi-3759-campus-platform/releases; `CHANGELOG.md`.
gitleaks on full history: CI job `gitleaks` (checkout with `fetch-depth: 0`) passes on every PR; one false positive (Grafana secret *name*) is allowlisted in `.gitleaks.toml` with a reason.

## 4. Cloud & network

VPC/subnets: evidence `01-network.txt` (Terraform outputs; VPC 10.13.0.0/16, public 10.13.1.0/24, private 10.13.11.0/24 and 10.13.12.0/24).

| Rule | Source | Port | Why |
|---|---|---|---|
| HTTP/HTTPS ingress | 0.0.0.0/0 | 80, 443 | the only public service |
| SSH | admin IP /32 | 22 | administration |
| Kubernetes API | admin IP /32 | 6443 | kubectl from the laptop |
| Cluster traffic | node security groups | all | server ↔ agents ↔ agents |
| Egress | NAT / all | all | image pulls, AWS APIs |

DB not public: evidence 01 — ports 3306 and 8123 time out from the internet; MySQL/ClickHouse pods run on agents with no public IP.
No keys on VMs: nodes use the `LabInstanceProfile` role; `aws sts get-caller-identity` on a node returns the assumed role, and `~/.aws/credentials` does not exist on the nodes (`docs/evidence/14-rebuild-verification.txt`: `arn:aws:sts::…:assumed-role/LabRole/i-…`, no `~/.aws/credentials` on the node).

## 5. Docker & registry

Dockerfile: `Dockerfile` (multi-stage, non-root, HEALTHCHECK). Final image size: 116 MB (`docs/evidence/14-rebuild-verification.txt`). Runs as: `uid=10001(app) gid=10001(app)`, root filesystem read-only (evidence 10).
Registry (ECR): one image `116 MB` carries tags `v1.0.1`, `v1.0.0` and git SHAs — `docs/evidence/16-registry-and-prod-release.txt`

## 6. Orchestration (cluster)

Cluster: k3s v1.37.3, 3 nodes (`kubectl get nodes -o wide` in `docs/evidence/14-rebuild-verification.txt`). Manifests: `k8s/`.
`kubectl get deploy,svc,ingress,hpa,pvc`, probes (`/readyz`, `/healthz`), limits, securityContext (drop ALL, no privilege escalation): `docs/evidence/10-runtime-inventory.txt`.
HPA scaling under load (target 70 %): `docs/evidence/06-hpa-under-load.txt` — 2 → 4 → 6 replicas at 190 req/s, 45 772 responses all 200.
Node failure drill: `docs/evidence/07-node-drain.txt` — cordon + drain of an app node, pods rescheduled, 120/120 readiness checks returned 200.
Rolling update with zero errors + rollback: `docs/evidence/05-rolling-update-and-rollback.txt` — `rollout restart` and `rollout undo` under load, 502/502 requests = 200.

## 7. Database: roles, policy, backups

Engine: MySQL 8.4.6, StatefulSet on an agent node (private subnet). ClickHouse 25.3 StatefulSet next to it.
Roles and grants: `k8s/db.yaml` and evidence 02 — `app_ro` cannot INSERT (ERROR 1142), `app_rw` cannot DROP (ERROR 1142), `admin` runs DDL.
Password policy in DB (14 + symbol): `validate_password.length=14`, `special_char_count=1`, set with `SET PERSIST`; weak passwords are rejected with ERROR 1819 (evidence 02).
Policy via `/api/admin/check-password`: unit tests `tests/test_app.py`; CI job `password-policy`.
Backups in object storage: S3 bucket `dv-arseniy-sapranidi-3759-backups`; retention 14 days (lifecycle rule); evidence 03.
Restore test: restore Job (`k8s/restore-job.yaml`), before/after row counts in evidence 03.
ClickHouse: events table `campus.events` — `SELECT action, count() ... GROUP BY action` in evidence 10; Grafana panel in `deploy/monitoring/dashboards/`.

## 8. Secret management

Where: SSM Parameter Store (SecureString) under `/dv-arseniy-sapranidi-3759/`; values are generated by `ops/set-secrets.sh`, never printed.
How they reach pods: External Secrets Operator (instance role, no access keys) → Kubernetes Secrets → env/file mounts (`*_FILE`).
Rotation: `ops/rotate-app-password.sh` rotated the `app_rw` password with MySQL dual passwords; during rotation 100/100 health checks returned 200 and `/api/items` works afterwards (evidence 09).
Nothing in git/images: gitleaks (CI, full history), Trivy image scan, `.gitignore` for state/keys; Docker image has no secrets (env only at runtime).

## 9. Security checks (CI gates)

| Gate | Tool | Workflow file | Blocking? |
|---|---|---|---|
| Secrets | gitleaks | `.github/workflows/ci.yml` | yes (required check) |
| Image | Trivy (HIGH/CRITICAL) | `ci.yml` job image-scan | yes |
| Dependencies | pip-audit | `ci.yml` job pip-audit | yes |
| IaC | trivy config | `ci.yml` job iac-scan | yes |
| Password policy | `ops/check_password_policy.py` | `ci.yml` job password-policy | yes |

A PR blocked by a gate and its fix: PR #20 (monitoring/logging) was blocked by gitleaks flagging the Grafana secret *name* `envFromSecret: ...grafana-env`; fixed by a line-level allowlist in `.gitleaks.toml` (commits "ci: allowlist ..." and "ci: match the gitleaks allowlist against the whole line").
Accepted exceptions: Trivy `AVD-AWS-0107` (HTTP/HTTPS must be public) and `AVD-AWS-0104` (egress for image pulls/AWS APIs), documented inline in `terraform/security.tf`.

## 10. Monitoring

Prometheus targets up: evidence 10 (app ×4, mysql-exporter, node-exporter ×3, kubelet, apiserver, alertmanager, grafana, kube-state-metrics — all `up`).
Grafana dashboard (JSON in repo): `deploy/monitoring/dashboards/` (Grafana 13.4.0 answers `/grafana/api/health` = ok; the dashboard is provisioned from a ConfigMap by the sidecar; screenshot is shown in the demo video).
Alert rules (`deploy/monitoring/extra.yaml`): CampusHighErrorRate (>5 %), CampusHighLatencyP95 (>300 ms), CampusDatabaseDown, CampusPodRestarting, CampusNodeDiskUsage.
Alert fired on purpose: MySQL scaled to 0 → app returned 500/503 → `CampusHighErrorRate` (56.4 %) and `CampusDatabaseDown` firing in Prometheus and active in Alertmanager (evidence 08).

## 11. Logging

Stack: Loki (single binary, retention 168 h) + Alloy DaemonSet-style collector (`deploy/logging/`).
Tracing one request_id: evidence `04-logging.txt` (LogQL query by `request_id` returns the request across pods).

## 12. CI/CD

Workflows: `.github/workflows/ci.yml`, `.github/workflows/cd.yml`.
Runs: a PR run (e.g. PR #23 checks all green), a `main` deploy run (cd workflow on push to main) and a tag release run with manual approval for `prod` (v1.0.0): https://github.com/ars512/dv-arseniy-sapranidi-3759-campus-platform/actions — prod run for v1.0.1 (approved manually, success): https://github.com/ars512/dv-arseniy-sapranidi-3759-campus-platform/actions/runs/48621901541
Rollback: `kubectl rollout undo` or `cd` workflow_dispatch with an existing tag; proof in evidence 05.
Cloud auth from CI: self-hosted runner on the k3s server using the instance role; no cloud keys stored in GitHub (ADR-005).

## 13. Infrastructure as code

Layout: `terraform/` — `main.tf`, `network.tf`, `security.tf`, `compute.tf`, `storage.tf`, `outputs.tf`, `variables.tf`, `templates/`.
Clean plan after apply: `docs/evidence/15-clean-plan.txt` — `terraform plan -detailed-exitcode` returns 0, "No changes"
Destroy + apply from zero: destroy of 51 resources (`docs/evidence/11-teardown.txt`), then apply of the same 51 resources from zero in 2 min 26 s (`docs/evidence/12-apply-from-zero.log`), then `ops/set-secrets.sh`, `ops/bootstrap-cluster.sh` (`13-bootstrap-from-zero.log`), runner install and CD deploy: the app answered `/readyz` = ready with MySQL, S3 and ClickHouse (`14-rebuild-verification.txt`)
State: local state file `terraform/terraform.tfstate` (git-ignored); Learner Lab has no usable remote backend permissions. S3 buckets are created through the AWS CLI by `terraform_data` (ADR-006).

## 14. Decisions (ADRs)

| # | Decision | Alternatives considered | Why |
|---|---|---|---|
| 001 | k3s on EC2 | EKS | SCP and budget; EKS control plane alone costs as much as the nodes |
| 002 | Loki + Alloy | ELK, CloudWatch | variant requirement; cheap, JSON logs |
| 003 | SSM + External Secrets | Secrets Manager, k8s Secrets in git | works in the lab, no keys, rotation |
| 004 | CronJob dump to S3, 14-day lifecycle | EBS snapshots | portable, restore proven |
| 005 | Self-hosted runner | OIDC, stored keys | credentials expire in hours, no keys in GitHub |
| 006 | S3 via AWS CLI | aws_s3_bucket resource | SCP denies provider read calls |

Files: `docs/adr/`.

## 15. Cost and teardown

Monthly estimate: about $0.19/h ≈ $137 per month (3× t3.medium, NAT, EBS, public IPv4) — `docs/cost.md` (AWS Pricing Calculator numbers).
What I destroyed and when: `terraform destroy` on 2026-12-09 17:00 UTC, 51 resources destroyed; `docs/evidence/11-teardown.txt` shows no EC2, NAT, EIP, VPC, buckets or SSM parameters left. After the defence the stack was destroyed again on 2026-12-12 09:55 UTC with `terraform destroy` (51 resources); `docs/evidence/17-final-teardown.txt` shows no EC2, NAT, Elastic IP, EBS, VPC, ECR, S3 or SSM resources left, and the self-hosted runner was removed from GitHub. The live URL above is therefore no longer running; the system can be rebuilt from the repository (README, section Deploy from zero).

## 16. Reflection

Hardest: the Learner Lab restrictions — the SCP blocks EKS and several S3 read calls (solved with k3s and AWS-CLI-created buckets), credentials that expire every few hours (solved with a self-hosted runner and instance role instead of stored keys), and quoting problems between PowerShell and bash when driving the cluster (solved with scripts and base64 payloads).
Next with more time: HA control plane (3 servers) or managed EKS on a normal account, remote Terraform state with locking, OIDC for GitHub-hosted CD, object-store backend for Loki, and PITR (binlog) for MySQL instead of daily dumps.
