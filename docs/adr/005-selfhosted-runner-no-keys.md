# ADR-005: self-hosted runner, no cloud keys in GitHub
Status: accepted

**Context.** Learner Lab credentials expire every few hours and GitHub-hosted runners cannot reach a private cluster API without stored keys.
**Decision.** CI (lint, tests, gitleaks, Trivy, pip-audit, terraform fmt/validate, shellcheck) runs on GitHub-hosted runners. CD runs on a self-hosted runner on the k3s server and uses the instance role and a local kubeconfig. Environments `dev` and `prod` exist; `prod` needs a required reviewer. Branch protection requires 7 status checks and an up-to-date branch.
**Consequences.** Nothing sensitive in GitHub secrets. The runner is a trusted-code-only machine, so fork PR workflows must require approval.
