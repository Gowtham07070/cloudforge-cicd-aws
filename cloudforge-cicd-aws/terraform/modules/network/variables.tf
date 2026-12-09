variable "name" {
  type        = string
  description = "Name prefix applied to every resource"
}

variable "vpc_cidr" {
  type        = string
  description = "CIDR block for the VPC"
  default     = "10.0.0.0/16"
}

variable "az_count" {
  type        = number
  description = "Number of availability zones (and public subnets) to use"
  default     = 2
}
