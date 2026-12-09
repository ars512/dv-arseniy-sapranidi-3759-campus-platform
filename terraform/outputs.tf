output "server_public_ip" {
  description = "Elastic IP of the k3s server (the ingress answers here on port 80)."
  value       = aws_eip.server.public_ip
}

output "app_url" {
  value = "http://${aws_eip.server.public_ip}/"
}

output "ssh_command" {
  description = "SSH to the server (only works from the admin IP)."
  value       = "ssh -i ${var.prefix}-key.pem ubuntu@${aws_eip.server.public_ip}"
}

output "vpc_id" {
  value = aws_vpc.main.id
}

output "vpc_cidr" {
  value = aws_vpc.main.cidr_block
}

output "public_subnet" {
  value = { id = aws_subnet.public.id, cidr = aws_subnet.public.cidr_block }
}

output "private_subnets" {
  value = [for s in aws_subnet.private : { id = s.id, cidr = s.cidr_block }]
}

output "agent_private_ips" {
  value = aws_instance.agent[*].private_ip
}

output "ecr_repository_url" {
  value = aws_ecr_repository.app.repository_url
}

output "backup_bucket" {
  value = aws_s3_bucket.this["backups"].bucket
}

output "files_bucket" {
  value = aws_s3_bucket.this["files"].bucket
}

output "secret_parameter_names" {
  description = "SSM parameters to fill with ops/set-secrets.sh"
  value       = [for p in aws_ssm_parameter.secret : p.name]
}
