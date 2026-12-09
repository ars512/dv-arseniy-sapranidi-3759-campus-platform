# k3s on EC2 (cluster variant fallback: managed-k8s-if-credits -> k3s, see docs/adr/0001-k3s-instead-of-eks.md).
#   1 server in the public subnet: control plane + Traefik ingress (80/443)
#   N agents in the private subnets; agent 0 is labelled role=data and hosts MySQL and ClickHouse
# Nodes use the instance profile (LabInstanceProfile): no cloud keys on any VM.

data "aws_ssm_parameter" "ubuntu_ami" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

resource "tls_private_key" "ssh" {
  algorithm = "ED25519"
}

resource "aws_key_pair" "main" {
  key_name   = "${var.prefix}-key"
  public_key = tls_private_key.ssh.public_key_openssh
}

# Written next to the code, ignored by git (*.pem).
resource "local_sensitive_file" "ssh_key" {
  content         = tls_private_key.ssh.private_key_openssh
  filename        = "${path.module}/${var.prefix}-key.pem"
  file_permission = "0600"
}

resource "aws_eip" "server" {
  domain = "vpc"
  tags   = { Name = "${var.prefix}-server-eip" }
}

resource "aws_instance" "server" {
  ami                         = data.aws_ssm_parameter.ubuntu_ami.value
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.server.id]
  key_name                    = aws_key_pair.main.key_name
  iam_instance_profile        = var.instance_profile_name
  associate_public_ip_address = true # temporary address for the first boot; the Elastic IP replaces it

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 2          # pods may reach the instance role through the node
  }

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
    encrypted   = true
  }

  user_data = templatefile("${path.module}/templates/server.sh.tftpl", {
    prefix         = var.prefix
    region         = var.region
    public_ip      = aws_eip.server.public_ip
    refresh_script = base64encode(file("${path.module}/../ops/refresh-ecr-secret.sh"))
  })

  tags       = { Name = "${var.prefix}-k3s-server" }
  depends_on = [aws_ssm_parameter.k3s_token, aws_internet_gateway.main]
}

resource "aws_eip_association" "server" {
  instance_id   = aws_instance.server.id
  allocation_id = aws_eip.server.id
}

resource "aws_instance" "agent" {
  count                  = var.agent_count
  ami                    = data.aws_ssm_parameter.ubuntu_ami.value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private[count.index % 2].id
  vpc_security_group_ids = [aws_security_group.agent.id]
  key_name               = aws_key_pair.main.key_name
  iam_instance_profile   = var.instance_profile_name

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
    encrypted   = true
  }

  user_data = templatefile("${path.module}/templates/agent.sh.tftpl", {
    prefix    = var.prefix
    region    = var.region
    server_ip = aws_instance.server.private_ip
    node_role = count.index == 0 ? "data" : "app"
  })

  tags       = { Name = "${var.prefix}-k3s-agent-${count.index}" }
  depends_on = [aws_nat_gateway.main, aws_ssm_parameter.k3s_token]
}
