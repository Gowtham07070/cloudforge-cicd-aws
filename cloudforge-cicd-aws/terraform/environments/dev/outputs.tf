output "app_url" {
  description = "URL of the load balancer (open /health to test)"
  value       = "http://${module.compute.alb_dns_name}"
}

output "asg_name" {
  description = "Name of the Auto Scaling Group"
  value       = module.compute.asg_name
}

output "github_actions_role_arn" {
  description = "IAM role the GitHub Actions deploy job assumes through OIDC"
  value       = aws_iam_role.github_deploy.arn
}

output "region" {
  description = "AWS region of the deployment"
  value       = var.region
}
