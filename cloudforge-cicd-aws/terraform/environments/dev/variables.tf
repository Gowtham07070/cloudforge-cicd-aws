variable "region" {
  type        = string
  description = "AWS region to deploy into"
  default     = "ap-south-1"
}

variable "vpc_cidr" {
  type        = string
  description = "CIDR block for the VPC"
  default     = "10.0.0.0/16"
}

variable "container_image" {
  type        = string
  description = "Container image to run (must be public or pullable without credentials)"
  default     = "ghcr.io/gowtham07070/cloudforge-cicd-aws:latest"
}

variable "instance_type" {
  type        = string
  description = "EC2 instance type"
  default     = "t3.micro"
}

variable "desired_capacity" {
  type        = number
  description = "Number of instances to run (2 spreads them across two availability zones)"
  default     = 2
}

variable "github_repository" {
  type        = string
  description = "GitHub repository (owner/name) allowed to assume the deploy role"
  default     = "Gowtham07070/cloudforge-cicd-aws"
}

variable "create_github_oidc_provider" {
  type        = bool
  description = "Create the GitHub OIDC provider. Set to false if your AWS account already has one"
  default     = true
}
