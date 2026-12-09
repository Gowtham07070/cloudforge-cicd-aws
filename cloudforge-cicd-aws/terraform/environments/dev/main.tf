locals {
  name = "cloudforge-dev"
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = "cloudforge"
      Environment = "dev"
      ManagedBy   = "terraform"
    }
  }
}

module "network" {
  source = "../../modules/network"

  name     = local.name
  vpc_cidr = var.vpc_cidr
  az_count = 2
}

module "compute" {
  source = "../../modules/compute"

  name              = local.name
  vpc_id            = module.network.vpc_id
  vpc_cidr          = module.network.vpc_cidr
  public_subnet_ids = module.network.public_subnet_ids
  container_image   = var.container_image
  instance_type     = var.instance_type
  desired_capacity  = var.desired_capacity
  max_size          = var.desired_capacity + 1
}
