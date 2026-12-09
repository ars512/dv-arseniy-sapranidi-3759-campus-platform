# Least privilege: only the ingress is public. SSH and the Kubernetes API are limited to
# your IP. Nothing opens a database port to the internet; MySQL (3306) and ClickHouse
# (8123) are reachable only from inside the VPC (and Kubernetes NetworkPolicies narrow it more).

resource "aws_security_group" "server" {
  name_prefix = "${var.prefix}-server-"
  description = "k3s server: public ingress, SSH and API from the admin IP only"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${var.prefix}-server-sg" }
  lifecycle { create_before_destroy = true }
}

resource "aws_security_group" "agent" {
  name_prefix = "${var.prefix}-agent-"
  description = "k3s agents in the private subnets: VPC-internal traffic only"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${var.prefix}-agent-sg" }
  lifecycle { create_before_destroy = true }
}

#trivy:ignore:AVD-AWS-0107 reason: HTTP/HTTPS ingress must be reachable from the internet (the only public service)
resource "aws_vpc_security_group_ingress_rule" "http" {
  security_group_id = aws_security_group.server.id
  description       = "HTTP to the ingress"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
}

#trivy:ignore:AVD-AWS-0107 reason: HTTP/HTTPS ingress must be reachable from the internet (the only public service)
resource "aws_vpc_security_group_ingress_rule" "https" {
  security_group_id = aws_security_group.server.id
  description       = "HTTPS to the ingress"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "ssh" {
  security_group_id = aws_security_group.server.id
  description       = "SSH from the admin IP only"
  cidr_ipv4         = local.my_ip_cidr
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "kube_api" {
  security_group_id = aws_security_group.server.id
  description       = "Kubernetes API from the admin IP only"
  cidr_ipv4         = local.my_ip_cidr
  from_port         = 6443
  to_port           = 6443
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "server_from_agents" {
  security_group_id            = aws_security_group.server.id
  description                  = "Cluster traffic from the agents"
  referenced_security_group_id = aws_security_group.agent.id
  ip_protocol                  = "-1"
}

resource "aws_vpc_security_group_ingress_rule" "agent_from_server" {
  security_group_id            = aws_security_group.agent.id
  description                  = "Cluster traffic from the server"
  referenced_security_group_id = aws_security_group.server.id
  ip_protocol                  = "-1"
}

resource "aws_vpc_security_group_ingress_rule" "agent_from_agents" {
  security_group_id            = aws_security_group.agent.id
  description                  = "Cluster traffic between agents"
  referenced_security_group_id = aws_security_group.agent.id
  ip_protocol                  = "-1"
}

#trivy:ignore:AVD-AWS-0104 reason: nodes must pull images, packages and talk to AWS APIs; ingress is what is restricted
resource "aws_vpc_security_group_egress_rule" "server_all" {
  security_group_id = aws_security_group.server.id
  description       = "Outbound (image pulls, AWS APIs)"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

#trivy:ignore:AVD-AWS-0104 reason: nodes must pull images, packages and talk to AWS APIs; ingress is what is restricted
resource "aws_vpc_security_group_egress_rule" "agent_all" {
  security_group_id = aws_security_group.agent.id
  description       = "Outbound via NAT (image pulls, AWS APIs)"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}
