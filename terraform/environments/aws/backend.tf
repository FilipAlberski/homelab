# The bucket name contains the account ID, so it is passed to terraform init.
terraform {
  backend "s3" {
    key          = "aws/terraform.tfstate"
    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true
  }
}
