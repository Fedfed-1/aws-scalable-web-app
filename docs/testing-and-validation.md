# Testing and validation

Everything below can be reproduced without an AWS account, except the optional `terraform plan` against real credentials. CI runs the offline checks on every push and pull request.

## Table of contents

- [What was validated](#what-was-validated)
- [Application tests](#application-tests)
- [Local HTTP smoke test](#local-http-smoke-test)
- [Terraform validation](#terraform-validation)
- [User data syntax](#user-data-syntax)
- [Plan-level assertions](#plan-level-assertions)
- [Continuous integration](#continuous-integration)
- [What is not tested](#what-is-not-tested)

## What was validated

| Check | Command | Result |
| --- | --- | --- |
| Application unit tests | `npm test` in `source/app` | 8 passed, 0 failed |
| Terraform formatting | `terraform fmt -check -recursive` | Clean |
| Terraform initialization | `terraform init -backend=false` | Providers downloaded, lock file written |
| Terraform validation | `terraform validate` | Success, configuration valid |
| Bootstrap shell syntax | Render template with `terraform console`, then `bash -n` | Syntax OK |
| Local HTTP smoke test | Express server + curl on `/`, `/static/styles.css`, `/api/health` | 200 / 200 / degraded 200 without DB |
| Artifact packaging | `terraform plan -target=data.archive_file.app` | ZIP contains all nine app files |
| Diagram assets | Headless Chrome load of `architecture.html`, inspect `document.images` | 26 icon references load, zero broken images |

## Application tests

`source/app/test/app.test.js` uses Node's built-in `node:test` runner with no test framework dependency. It injects fake `db`, `config`, `logger`, and identity functions into `createApp`, so no database or AWS calls occur.

Covered behavior:

- `/` returns HTML with the deployed version substituted
- `/api/health` reports healthy with a working database
- `/api/health` reports degraded when the database is not configured
- `/api/health` reports unhealthy with HTTP 503 when a database check fails
- `/api/info` returns version, environment, and instance identity
- task validation rejects an empty title and an invalid status
- task creation, update, and delete call the injected database layer
- unknown `/api/*` routes return a structured 404

Run them:

```bash
cd source/app
npm ci
npm test
```

## Local HTTP smoke test

Start the app without database configuration:

```bash
cd source/app
npm start
```

In another terminal:

```bash
curl -sS -o /dev/null -w '%{http_code}\n' http://localhost:3000/
curl -sS -o /dev/null -w '%{http_code}\n' http://localhost:3000/static/styles.css
curl -sS http://localhost:3000/api/health
```

Expected: `200`, `200`, and a JSON body with `status: "degraded"` and `database: "not_configured"` — the app is healthy without a database only in this local mode; in AWS, missing DB configuration indicates a bootstrap problem.

The helper script automates this:

```bash
./scripts/smoke-test.sh
```

## Terraform validation

```bash
cd source/terraform
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
```

`terraform validate` checks resource schemas, references, and types without contacting AWS. It also evaluates two `check` blocks:

- `two_availability_zones` — the selected region must have at least two AZs
- `dns_configuration` — `domain_name` and `hosted_zone_id` must be both set or both empty

Validation preconditions on the ASG enforce `min <= desired <= max` and `min >= 2`.

The provider version is pinned in `.terraform.lock.hcl` so CI and local runs resolve the same provider version.

## User data syntax

The launch template embeds a Terraform template. To validate the rendered shell script without AWS:

```bash
cd source/terraform
echo 'templatefile("user_data/app-bootstrap.sh.tftpl", {aws_region="us-east-1",ssm_prefix="/taskboard-prod",app_port=3000,artifact_bucket="bucket",artifact_key="app/taskboard.zip",app_version="abc123",log_group_name="/aws/ec2/taskboard-prod/app",cloudwatch_config_param="/taskboard-prod/cloudwatch/config",environment="prod"})' \
  | terraform console 2>/dev/null > /tmp/userdata.sh
bash -n /tmp/userdata.sh
```

The rendered script was checked for correct command substitution, retry loops, environment file generation, systemd unit creation, and CloudWatch agent startup.

## Plan-level assertions

With AWS credentials configured, the following verifies the full graph without creating resources:

```bash
cd source/terraform
terraform plan -out=tfplan
```

Review the plan for: six subnets, two NAT gateways, one ALB, one target group, one ASG, one launch template, one Multi-AZ DB instance, two S3 buckets, one CloudFront distribution, one WAF ACL and association, SSM parameters, IAM roles/policies, SNS topic, dashboard, alarms, and a budget. No resource should be planned for replacement on a second `terraform plan` with no changes.

For a quick offline check of artifact packaging:

```bash
AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test \
  terraform plan -refresh=false -target=data.archive_file.app
unzip -l taskboard-app.zip
```

## Continuous integration

[`.github/workflows/validate.yml`](../.github/workflows/validate.yml) runs on push and pull request:

1. `terraform fmt -check -recursive`
2. `terraform init -backend=false` and `terraform validate`
3. `npm ci` and `npm test` for the application
4. `bash -n` on repository shell scripts

CI never runs `terraform apply` or touches AWS. The `AWS_*` dummy values used in local artifact checks are not needed in CI because `archive_file` is provider-independent.

## What is not tested

- No live AWS deployment was performed for this repository; `terraform apply` behavior beyond plan-time validation has not been exercised end to end.
- No real Multi-AZ failover, scaling event, WAF attack, or CloudFront propagation test has been run.
- The diagram PNG is generated locally from the HTML source; visual review is manual.
- Browser rendering of the UI was checked by serving the Express app locally and requesting its routes, not by automated browser tests.
