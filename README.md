# Alumni mentors — campus platform in production

CSS4003 DevOps 2 final project, "My Service in Production". Owner: Arseniy Sapranidi (3759), prefix `dv-arseniy-sapranidi-3759`.
Live demo (while the lab runs): http://98.90.22.149/ · health: `/readyz` · metrics: `/metrics`.

The Alumni mentors service runs on AWS: a self-built k3s cluster (1 server + 2 agents) with MySQL, ClickHouse, S3 attachments,
Prometheus/Grafana, Loki/Alloy and a GitHub Actions pipeline that deploys without any cloud keys stored in GitHub.
Personal variant: [docs/variant.md](docs/variant.md).

## Architecture

```mermaid
flowchart LR
  U[User] -->|HTTP :80| T[Traefik ingress<br/>k3s server, public subnet]
  subgraph VPC["VPC 10.13.0.0/16"]
    subgraph pub["public subnet 10.13.1.0/24"]
      T
      S[k3s server]
    end
    subgraph priv["private subnets 10.13.11.0/24, 10.13.12.0/24"]
      A1[k3s agent-0]
      A2[k3s agent-1]
    end
    T --> APP[app Deployment<br/>2-6 pods, HPA 70%]
    APP --> MY[(MySQL 8.4 StatefulSet)]
    APP --> CH[(ClickHouse StatefulSet)]
    ES[External Secrets Operator] -.->|instance role| SSM[(SSM Parameter Store)]
    ES -.-> SEC[k8s Secrets] -.-> APP
    PR[Prometheus + Alertmanager + Grafana] --> APP
    AL[Alloy] --> LK[Loki]
    BK[Backup CronJob 01:01 UTC] --> MY
    BK --> CH
  end
  APP -->|instance role| S3[(S3 attachments)]
  BK --> S3B[(S3 backups, 14 d lifecycle)]
  GH[GitHub Actions CI] -->|push image| ECR[(ECR)]
  RUN[Self-hosted runner on server] -->|kubectl, instance role| APP
  GH --> RUN
```

Decisions are recorded in [docs/adr/](docs/adr/). Change history: [CHANGELOG.md](CHANGELOG.md). Evidence for every rubric area: [docs/evidence/](docs/evidence/).

## Deploy from zero

Prerequisites: AWS credentials (Learner Lab), Terraform >= 1.6, AWS CLI, kubectl, git.

```bash
cd terraform && terraform init && terraform apply     # VPC, 3 EC2, ECR, SSM, IAM (S3 buckets via AWS CLI, see ADR-006)
ssh -i terraform/*.pem ubuntu@<ip> cat /etc/rancher/k3s/k3s.yaml   # save as kubeconfig, replace 127.0.0.1 by the public IP
cd .. && bash ops/set-secrets.sh                     # generate secrets into SSM (policy: 14 chars + symbol)
bash ops/bootstrap-cluster.sh                        # ESO, monitoring, logging (the app is deployed by CD)
bash ops/install-runner.sh                           # self-hosted GitHub runner (CD)
curl http://<server_public_ip>/readyz                # {"ready":true,"checks":{"db":true,"storage":true}}
```

Teardown: `cd terraform && terraform destroy` (buckets are emptied by a destroy provisioner).

## Operations

| Task | Command |
|---|---|
| Release | merge PR to `main` (CI gates) -> CD deploys `dev`; push tag `vX.Y.Z` -> `prod` after manual approval |
| Rollback | `kubectl -n dv-arseniy-sapranidi-3759 rollout undo deploy/dv-arseniy-sapranidi-3759-app` |
| Manual backup | `kubectl -n dv-arseniy-sapranidi-3759 create job --from=cronjob/dv-arseniy-sapranidi-3759-backup backup-manual-$RANDOM` |
| Restore | apply `k8s/restore-job.yaml` (proof: `docs/evidence/03-*`) |
| Rotate DB password | `bash ops/rotate-app-password.sh` (zero downtime, `docs/evidence/09-*`) |
| Logs | Grafana -> Explore -> Loki, filter by `request_id` |
| Troubleshooting | `kubectl get pods -A`, `kubectl describe`, `kubectl logs`, `ops/healthcheck.sh` |

## Rubric coverage

| Area | Where |
|---|---|
| IaC, network, least-privilege | `terraform/`, [evidence 01](docs/evidence/) |
| Containers, non-root, read-only FS | `Dockerfile`, `docs/evidence/10-runtime-inventory.txt` |
| Orchestration, HPA, PDB, rolling update | `k8s/`, evidence 05, 06, 07 |
| Database roles, password policy, backup/restore | `k8s/db.yaml`, `k8s/backup.yaml`, evidence 02, 03 |
| Secrets | ESO + SSM, [ADR-003](docs/adr/003-secrets-eso-ssm.md), evidence 09 |
| CI/CD and security gates | `.github/workflows/`, [ADR-005](docs/adr/005-selfhosted-runner-no-keys.md) |
| Monitoring, alerts, logging | `deploy/monitoring`, `deploy/logging`, evidence 04, 08 |

## Application

## What the app does

- Stores **items** (title, description) in a relational database:
  **PostgreSQL** or **MySQL**.
- Stores **attachments** in object storage: a local folder, **Amazon S3** or
  **Google Cloud Storage**.
- Optionally records every write as an event in **ClickHouse** (analytics).
- Exposes **health checks**, **Prometheus metrics** and **JSON logs**.
- Has a **password policy checker** you can use in your security checks.

## Run it locally (5 minutes)

You need Docker with Compose.

```bash
cp .env.example .env            # edit the values; never commit .env
docker compose up --build       # app + PostgreSQL
curl localhost:8000/readyz      # {"ready":true,...}
curl -X POST localhost:8000/api/items -H 'content-type: application/json' -d '{"title":"hello"}'
```

Other local setups:

```bash
# MySQL instead of PostgreSQL: switch DB_URL in .env to the mysql line, then
docker compose --profile mysql up --build
# ClickHouse analytics: uncomment CLICKHOUSE_URL in .env, then
docker compose --profile clickhouse up --build
# Prometheus (:9090) + Grafana (:3000, admin / GRAFANA_ADMIN_PASSWORD) with a ready dashboard
docker compose --profile monitoring up --build
# Port already taken on your machine? APP_PORT=8080 GRAFANA_PORT=3300 docker compose ...
```

Run the tests and the linter without Docker:

```bash
make venv && make test && make lint
```

## Configuration (environment variables)

Every setting is an environment variable. **Any secret can instead be read from
a file**: set `NAME_FILE=/path/to/file` (this is how Kubernetes and Docker
secrets are mounted).

| Variable | Required | Example / default | Meaning |
|---|---|---|---|
| `SECRET_KEY` | **yes** | 48 random chars | App secret. The app refuses to start if it's missing or shorter than 32 characters. |
| `DB_URL` | **yes** | `postgresql+psycopg://app_rw:${DB_PASSWORD}@db:5432/campus` | Database. Use `mysql+pymysql://...` for MySQL. |
| `DB_PASSWORD` | if `DB_URL` has `${DB_PASSWORD}` | from your secret manager | Filled into `DB_URL` and URL-encoded by the app. |
| `CLICKHOUSE_URL` | no | `clickhouse://analytics:PW@clickhouse:8123/campus` | Enables the ClickHouse events table. |
| `STORAGE_BACKEND` | no | `local` · `s3` · `gcs` | Where attachments go. |
| `BUCKET` | for s3/gcs | `ivanov-230103-files` | Bucket name (or a folder for `local`). |
| `APP_NAME` | no | `campus-app` | Shown on the home page. |
| `APP_OWNER` | no | `Ivanov Ivan (230103001)` | **Put your name and ID here.** Shown on `/` and `/info`. |
| `APP_VERSION`, `GIT_SHA` | no | set by your CI | Shown on `/info`; useful to prove which release is running. |
| `LOG_LEVEL`, `LOG_FORMAT` | no | `INFO`, `json` | Logging. Keep JSON in production. |
| `PASSWORD_MIN_LENGTH` | no | `12` | Used by the password checker. |

Cloud credentials are **not** configured here. boto3 (AWS) and
google-cloud-storage (GCP) use their default credential chains: an instance
role or service account in the cloud, `AWS_ENDPOINT_URL` for local emulators.
Never put access keys in the image, the repo or `.env` files you commit.

## Endpoints

| Method & path | What it does |
|---|---|
| `GET /` | HTML page with app name, owner, version and the host that served it |
| `GET /info` | JSON: version, git sha, hostname, db engine, storage backend |
| `GET /healthz` | Liveness: the process is up (no dependencies checked) |
| `GET /readyz` | Readiness: database and storage reachable, else **503** |
| `GET /metrics` | Prometheus: `http_requests_total`, `http_request_duration_seconds`, `items_total`, `db_up` |
| `GET/POST /api/items` | List (with `limit`, `offset`) / create items |
| `GET/PUT/DELETE /api/items/{id}` | Read / update / delete one item |
| `POST/GET /api/items/{id}/attachment` | Upload / download a file (multipart field `file`, max 10 MB) |
| `POST /api/admin/check-password` | `{"password": "..."}` → which policy rules pass |

Interactive API docs: `http://localhost:8000/docs`.

## What's in the repo

```
app/                 the service (FastAPI, SQLAlchemy, prometheus-client)
app/sql/             EXAMPLE least-privilege roles for PostgreSQL / MySQL, ClickHouse DDL
tests/               pytest suite (uses SQLite, no services needed)
Dockerfile           multi-stage, non-root, with HEALTHCHECK
compose.yaml         LOCAL development only
deploy/local/        Prometheus + Grafana config for the local monitoring profile
.github/workflows/   ci.yml: lint + tests only
```
