variable "prefix" {
  description = "Variant resource_prefix: the start of every resource name."
  type        = string
  default     = "dv-arseniy-sapranidi-3759"
}

variable "region" {
  description = "AWS region. The Learner Lab only allows us-east-1 and us-west-2."
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "Variant vpc_cidr."
  type        = string
  default     = "10.13.0.0/16"
}

variable "my_ip_cidr" {
  description = "CIDR allowed for SSH and the Kubernetes API. Empty = detect the current public IP."
  type        = string
  default     = ""
}

variable "instance_type" {
  description = "VM size for every k3s node."
  type        = string
  default     = "t3.medium"
}

variable "agent_count" {
  description = "Number of k3s agent nodes (private subnet). Node 0 is labelled role=data and hosts the databases."
  type        = number
  default     = 2
}

variable "instance_profile_name" {
  description = "Existing instance profile: LabInstanceProfile in the Learner Lab (IAM roles cannot be created there)."
  type        = string
  default     = "LabInstanceProfile"
}

variable "backup_retention_days" {
  description = "Variant backup_retention_days: lifecycle rule on the backup bucket."
  type        = number
  default     = 14
}
