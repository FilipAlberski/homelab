# Credentials come from the environment, never from files in this repository.
provider "aws" {
  region = "eu-central-1"

  # Route 53 records have no tags. This covers resources added later.
  default_tags {
    tags = {
      Project     = "homelab"
      Environment = "aws"
      ManagedBy   = "terraform"
    }
  }
}
