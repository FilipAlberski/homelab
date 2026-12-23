terraform {
  # The aws environment locks its S3 state without DynamoDB, which needs 1.11.
  required_version = ">= 1.11.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "6.75.0"
    }
  }
}
