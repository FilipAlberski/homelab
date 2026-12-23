variable "account_id" {
  description = "AWS account that may be changed. Also makes the bucket name unique."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "account_id must have 12 digits."
  }
}

variable "zone_name" {
  description = "Test subdomain delegated to Route 53, for example aws.example.com."
  type        = string

  validation {
    condition     = can(regex("^([a-z0-9-]+\\.){2,}[a-z]+$", var.zone_name))
    error_message = "Use a subdomain, not the whole domain."
  }
}

variable "github_sub_prefix" {
  description = "Start of the OIDC sub claim, with the owner and repository IDs."
  type        = string

  validation {
    condition     = can(regex("^repo:[A-Za-z0-9-]+@[0-9]+/[A-Za-z0-9._-]+@[0-9]+$", var.github_sub_prefix))
    error_message = "Use repo:OWNER@OWNER_ID/REPO@REPO_ID without wildcards."
  }
}

variable "budget_email" {
  description = "Address that receives the cost alerts."
  type        = string
}
