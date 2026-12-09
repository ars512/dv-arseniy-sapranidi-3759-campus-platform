# ADR-001: self-built k3s instead of managed EKS
Status: accepted

**Context.** The variant says `managed-k8s-if-credits`, with k3s as the fallback. The AWS Learner Lab has a $50 budget and an SCP that blocks EKS-related IAM actions.
**Decision.** Run k3s on three EC2 instances (1 server, 2 agents) built by Terraform.
**Consequences.** Cost is about $0.10/h for three t3 instances against EKS control plane at $0.10/h alone plus nodes. We own upgrades and the control plane, and the server is a single point of failure (accepted for a course project, mitigated by reproducible Terraform + backups). Traefik and local-path storage come built in.
