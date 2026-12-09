# ADR-006: S3 buckets created with the AWS CLI from Terraform
Status: accepted

**Context.** The Learner Lab SCP denies several S3 read actions the AWS provider calls while refreshing `aws_s3_bucket` (tagging, ACL, versioning, ...), so `terraform apply` fails.
**Decision.** Buckets are `terraform_data` resources with `local-exec` provisioners: `aws s3api create-bucket` on create and `aws s3 rb --force` on destroy. Lifecycle (14 days) is set the same way.
**Consequences.** Still declarative and reproducible with `apply`/`destroy`, but drift in bucket settings is not detected by Terraform.
