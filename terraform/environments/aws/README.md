# AWS test zone

A small test: Terraform manages one Route 53 record, and GitHub Actions can plan
it with temporary credentials instead of stored AWS keys. Nothing is deployed yet.

| Directory | Contents | State | Applied by |
|---|---|---|---|
| `aws-bootstrap` | state bucket, test zone, GitHub OIDC provider and role, budget alert | local file | a person |
| `aws` | one TXT record | S3, versioned and locked | a person, planned in CI |

The bucket has to exist before it can hold state, so `aws-bootstrap` keeps its own
state on the workstation. The `make` targets accept only `lab` and `prod`, so
`make apply` and `make site` never touch AWS.

## Set up

Sign in with a temporary admin session (not root access keys) and check the account:

```sh
aws sts get-caller-identity
cd terraform/environments/aws-bootstrap
cp terraform.tfvars.example terraform.tfvars   # fill in your values
terraform init
terraform plan -out=.tfplan
terraform apply .tfplan
terraform output
```

At the DNS provider of the parent domain, add the four `name_servers` as NS records
for the subdomain. Then create the record:

```sh
cd ../aws
cp terraform.tfvars.example terraform.tfvars   # zone_id from the output
terraform init -backend-config="bucket=$(terraform -chdir=../aws-bootstrap output -raw state_bucket)"
terraform plan -out=.tfplan
terraform apply .tfplan
dig +short TXT terraform-test.aws.example.com
```

## Who can use the role

The role accepts one exact `sub` claim: this repository, by name and ID, on `main`.
A pull request gets a claim ending in `:pull_request`, and a workflow in a fork gets
the IDs of the fork, so neither matches. A job with `environment:` gets a different
claim too. The role can read the test zone and this state file, but change nothing.

The tests check this with a mocked provider and need no AWS account:

```sh
terraform init -backend=false   # in either directory
terraform test
```

## Plan in GitHub Actions

Not enabled. Once the account exists, save this as `.github/workflows/aws-plan.yml`
and add the secrets `AWS_PLAN_ROLE_ARN`, `AWS_STATE_BUCKET` and `AWS_ZONE_ID`.
Logs of a public repository are public, secrets are masked in them.

```yaml
---
name: aws-plan

"on":
  workflow_dispatch:
  push:
    branches: [main]
    paths: ["terraform/environments/aws/**"]

permissions:
  contents: read
  id-token: write # lets the job request an OIDC token

jobs:
  plan:
    if: github.ref == 'refs/heads/main'
    runs-on: ubuntu-24.04
    timeout-minutes: 10
    defaults:
      run:
        working-directory: terraform/environments/aws
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      - uses: hashicorp/setup-terraform@dfe3c3f87815947d99a8997f908cb6525fc44e9e # v4.0.1
        with:
          terraform_version: "1.17.2"
      - uses: aws-actions/configure-aws-credentials@789683517d297d8e6dae7a179e3ab5483a61a739 # v6.3.3
        with:
          role-to-assume: ${{ secrets.AWS_PLAN_ROLE_ARN }}
          aws-region: eu-central-1
          mask-aws-account-id: true
      - run: terraform init -input=false -lockfile=readonly -backend-config="bucket=$BUCKET"
        env:
          BUCKET: ${{ secrets.AWS_STATE_BUCKET }}
      # The role cannot write the lock file, so this plan does not take the lock.
      - run: terraform plan -input=false -lock=false
        env:
          TF_VAR_zone_id: ${{ secrets.AWS_ZONE_ID }}
```

## Cost

About 0.51 USD a month before tax, prices checked on 2026-12-23:

| Item | Price |
|---|---|
| Hosted zone | [0.50 USD a month](https://aws.amazon.com/route53/pricing/), free if deleted within 12 hours |
| DNS queries | 0.40 USD per million |
| State bucket in Frankfurt | [0.0245 USD per GB a month](https://aws.amazon.com/s3/pricing/), the state is a few KB |
| Budget with email alerts | [free](https://aws.amazon.com/aws-cost-management/aws-budgets/pricing/) |

The budget sends an email at 1 USD of actual cost and when the forecast passes 2 USD.
It only warns, it does not stop anything.

## Clean up

- [ ] Run `terraform destroy` in `aws`.
- [ ] Remove the NS records of the subdomain at the parent DNS provider. Do this before
      deleting the zone, so nobody else can take over the delegated name.
- [ ] Empty the state bucket in the S3 console, including old versions. Terraform refuses
      to delete a bucket that still has objects.
- [ ] Run `terraform destroy` in `aws-bootstrap`. This removes the budget alert too.
- [ ] Delete the workflow and its GitHub secrets.
- [ ] Check Billing a few days later for remaining costs.
