# ADR-003: secrets in SSM Parameter Store via External Secrets Operator
Status: accepted

**Context.** No secrets in git, images or GitHub; the Learner Lab does not allow Secrets Manager reliably, SSM works.
**Decision.** Secrets live in SSM Parameter Store (SecureString). External Secrets Operator reads them with the EC2 instance role (no access keys) and creates Kubernetes Secrets. Passwords follow the policy of 14 chars + a symbol, checked in CI.
**Consequences.** Rotation = update SSM + rolling restart; MySQL dual password (`RETAIN CURRENT PASSWORD`) gives zero downtime (`ops/rotate-app-password.sh`, evidence 09). Kubernetes Secrets are still base64 in etcd; accepted.
