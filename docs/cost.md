# Cost estimate (us-east-1, on-demand, AWS Pricing Calculator style)

| Resource | Qty | Unit price | Per hour | Per 30 days |
|---|---|---|---|---|
| EC2 t3.medium (k3s server + 2 agents) | 3 | $0.0416/h | $0.125 | $90.0 |
| EBS gp3 30 GB (root) | 3 | $0.08/GB-month | $0.011 | $7.2 |
| NAT gateway | 1 | $0.045/h + $0.045/GB | $0.045 | $32.4 |
| Public IPv4 (NAT EIP + server) | 2 | $0.005/h | $0.010 | $7.2 |
| S3 (attachments + backups, <1 GB) | 2 buckets | $0.023/GB-month | ~0 | <$0.1 |
| ECR (<1 GB), SSM standard parameters | - | - | ~0 | <$0.1 |
| **Total** | | | **about $0.19/h** | **about $137** |

- The Learner Lab budget is $50: the stack costs about $4.6/day, so it must be destroyed after the defence (`terraform destroy`).
- Cost levers: use 1 NAT only (done), t3.small agents (-$30/month), stop instances outside demos, drop NAT with public agents (-$32/month, less secure).
- Teardown proof: after `terraform destroy` the commands `aws ec2 describe-instances`, `aws ec2 describe-nat-gateways` and `aws s3 ls` show no resources with the prefix `dv-arseniy-sapranidi-3759` (see `docs/evidence/11-teardown.txt`).
