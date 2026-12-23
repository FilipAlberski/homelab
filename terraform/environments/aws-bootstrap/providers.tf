# Credentials come from the environment, never from files in this repository.
provider "aws" {
  region = "eu-central-1"

  # Stops Terraform when the current credentials belong to another account.
  allowed_account_ids = [var.account_id]

  default_tags {
    tags = {
      Project     = "homelab"
      Environment = "aws-bootstrap"
      ManagedBy   = "terraform"
    }
  }
}
