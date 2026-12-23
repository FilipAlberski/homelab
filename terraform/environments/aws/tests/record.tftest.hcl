# Uses a mocked provider: no AWS account, credentials or costs.
mock_provider "aws" {}

variables {
  zone_id = "Z0EXAMPLE"
}

run "one_txt_record_in_the_test_zone" {
  command = plan

  assert {
    condition = (
      aws_route53_record.test.zone_id == "Z0EXAMPLE"
      && aws_route53_record.test.type == "TXT"
      && aws_route53_record.test.records == toset(["managed by terraform"])
    )
    error_message = "Expected one TXT record in the given zone."
  }
}
