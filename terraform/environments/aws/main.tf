resource "aws_route53_record" "test" {
  zone_id = var.zone_id
  name    = "terraform-test"
  type    = "TXT"
  ttl     = 300
  records = ["managed by terraform"]
}
