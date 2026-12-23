output "state_bucket" {
  description = "Bucket name for terraform init in the aws environment."
  value       = aws_s3_bucket.state.id
}

output "zone_id" {
  description = "zone_id for the aws environment."
  value       = aws_route53_zone.test.zone_id
}

output "name_servers" {
  description = "NS records to add for the subdomain at the parent domain's DNS provider."
  value       = aws_route53_zone.test.name_servers
}

output "github_role_arn" {
  description = "Role assumed by GitHub Actions."
  value       = aws_iam_role.github_plan.arn
}
