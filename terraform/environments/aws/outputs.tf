output "record_fqdn" {
  description = "Full name of the test record."
  value       = aws_route53_record.test.fqdn
}
