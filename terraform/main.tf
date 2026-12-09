terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
    http = {
      source  = "hashicorp/http"
      version = "~> 3.4"
    }
  }
  # State stays local and out of git (see .gitignore). Remote state in S3 is a possible upgrade.
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      Project = var.prefix
      Course  = "CSS4003"
    }
  }
}

data "aws_availability_zones" "available" {
  state = "available"
}

# Your current public IP: the only address allowed to use SSH and the Kubernetes API.
data "http" "my_ip" {
  url = "https://checkip.amazonaws.com"
}

locals {
  my_ip_cidr = var.my_ip_cidr != "" ? var.my_ip_cidr : "${chomp(data.http.my_ip.response_body)}/32"
  azs        = slice(data.aws_availability_zones.available.names, 0, 2)
}
