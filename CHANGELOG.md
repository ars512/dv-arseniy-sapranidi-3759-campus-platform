# Changelog
All notable changes follow [Keep a Changelog](https://keepachangelog.com/) and [SemVer](https://semver.org/).

## [1.0.1] - 2026-12-10
### Changed
- Whole system destroyed and rebuilt from zero (terraform apply, bootstrap, CD), re-verified; final report, cost estimate and rebuild evidence added. First release deployed to prod with approval.

## [1.0.0] - 2026-12-09
### Added
- Evidence pack `docs/evidence/` (network, restore, logging, rolling update, HPA, node drain, alerts, rotation, inventory).
- README with architecture diagram, deploy-from-zero and operations; ADR-001..006.
### Changed
- Report-ready production state: all rubric areas demonstrated on the live cluster.

## [0.2.0] - 2026-12-09
### Added
- Monitoring (kube-prometheus-stack, alerts 5xx > 5 %, p95 > 300 ms, dashboard), logging (Loki + Alloy), backup CronJob and restore Job, secret rotation script, HPA 70 %.
### Fixed
- ClickHouse URL password decoding; mysqldump `--no-tablespaces`; gitleaks false positive on the Grafana secret name.

## [0.1.0] - 2026-12-08
### Added
- Terraform (VPC 10.13.0.0/16, 3 EC2, ECR, SSM, IAM), k3s bootstrap, Kubernetes manifests, MySQL with roles and password policy, ClickHouse, External Secrets, CI/CD with security gates.
