variable "name" {
  type        = string
  description = "Name prefix applied to every resource"
}

variable "vpc_id" {
  type        = string
  description = "VPC to deploy into"
}

variable "vpc_cidr" {
  type        = string
  description = "VPC CIDR, used to restrict load balancer egress"
}

variable "public_subnet_ids" {
  type        = list(string)
  description = "Subnets for the load balancer and the instances"
}

variable "container_image" {
  type        = string
  description = "Container image to run (must be pullable without credentials)"
}

variable "app_port" {
  type        = number
  description = "Port the application listens on"
  default     = 3000
}

variable "instance_type" {
  type        = string
  description = "EC2 instance type"
  default     = "t3.micro"
}

variable "min_size" {
  type        = number
  description = "Minimum number of instances"
  default     = 1
}

variable "max_size" {
  type        = number
  description = "Maximum number of instances"
  default     = 2
}

variable "desired_capacity" {
  type        = number
  description = "Desired number of instances"
  default     = 1
}
