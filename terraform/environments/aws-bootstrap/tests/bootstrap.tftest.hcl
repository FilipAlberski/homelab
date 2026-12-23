# Uses a mocked provider: no AWS account, credentials or costs.
mock_provider "aws" {
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = {
      arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
    }
  }
  mock_resource "aws_s3_bucket" {
    defaults = { arn = "arn:aws:s3:::homelab-tfstate-123456789012" }
  }
  mock_resource "aws_route53_zone" {
    defaults = { arn = "arn:aws:route53:::hostedzone/Z0EXAMPLE" }
  }
}

variables {
  account_id        = "123456789012"
  zone_name         = "aws.example.com"
  github_sub_prefix = "repo:octo-org@123456/octo-repo@456789"
  budget_email      = "alerts@example.com"
}

run "only_main_is_trusted" {
  assert {
    condition = jsondecode(aws_iam_role.github_plan.assume_role_policy).Statement == [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = "repo:octo-org@123456/octo-repo@456789:ref:refs/heads/main"
        }
      }
    }]
    error_message = "The role must trust only the main branch, with an exact match."
  }
}

# Subjects are matched as patterns here, so a policy loosened with a wildcard fails too.
run "other_subjects_are_rejected" {
  assert {
    condition = alltrue([
      for subject in [
        "repo:octo-org@123456/octo-repo@456789:pull_request",         # pull request, also from a fork
        "repo:someone@999/octo-repo@888:ref:refs/heads/main",         # main branch of a fork
        "repo:octo-org@999/octo-repo@888:ref:refs/heads/main",        # same names, new owner
        "repo:octo-org@123456/octo-repo@456789:ref:refs/heads/other", # another branch
        "repo:octo-org@123456/octo-repo@456789:environment:aws",      # job with an environment
        ] : alltrue(flatten([
          for statement in jsondecode(aws_iam_role.github_plan.assume_role_policy).Statement : [
            for operator, keys in statement.Condition : [
              for pattern in flatten([keys["token.actions.githubusercontent.com:sub"]]) :
              !can(regex("^${replace(replace(pattern, ".", "\\."), "*", ".*")}$", subject))
            ]
          ]
      ]))
    ])
    error_message = "A subject other than the main branch matches the trust policy."
  }
}

run "role_reads_only_its_zone_and_state" {
  assert {
    condition = jsondecode(aws_iam_role_policy.github_plan.policy).Statement == [
      {
        Effect   = "Allow"
        Action   = ["route53:GetHostedZone", "route53:ListResourceRecordSets"]
        Resource = "arn:aws:route53:::hostedzone/Z0EXAMPLE"
      },
      {
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = "arn:aws:s3:::homelab-tfstate-123456789012"
      },
      {
        Effect   = "Allow"
        Action   = "s3:GetObject"
        Resource = "arn:aws:s3:::homelab-tfstate-123456789012/aws/terraform.tfstate"
      },
    ]
    error_message = "The role must only read the test zone and one state file."
  }
}

run "state_bucket_is_private_and_versioned" {
  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.state.block_public_acls,
      aws_s3_bucket_public_access_block.state.block_public_policy,
      aws_s3_bucket_public_access_block.state.ignore_public_acls,
      aws_s3_bucket_public_access_block.state.restrict_public_buckets,
      aws_s3_bucket_versioning.state.versioning_configuration[0].status == "Enabled",
    ])
    error_message = "The state bucket must block public access and keep old versions."
  }
}

run "wildcard_repository_is_refused" {
  command = plan
  variables {
    github_sub_prefix = "repo:octo-org@123456/*"
  }
  expect_failures = [var.github_sub_prefix]
}

run "name_only_subject_is_refused" {
  command = plan
  variables {
    github_sub_prefix = "repo:octo-org/octo-repo"
  }
  expect_failures = [var.github_sub_prefix]
}
