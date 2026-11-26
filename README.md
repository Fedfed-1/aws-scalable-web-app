**TaskBoard — Scalable Web Application on AWS** | **[🚧 Feature request](https://github.com/Fedfed-1/aws-scalable-web-app/issues/new?labels=enhancement&title=Feature%20request)** | **[🐛 Bug report](https://github.com/Fedfed-1/aws-scalable-web-app/issues/new?labels=bug&title=Bug%20report)** | **[❓ General question](https://github.com/Fedfed-1/aws-scalable-web-app/issues/new?labels=question&title=General%20question)**

**Note**: This repository is a reference implementation for an AWS Solutions Architect – Associate capstone. It contains the architecture, Terraform code, application code and runbooks. No live AWS deployment is performed here; follow [Build and Deploy](#4-build-and-deploy) to create the stack in your own account.

## Table of Content

- [Solution Overview](#solution-overview)
- [Architecture Diagram](#architecture-diagram)
- [Control Placement on Your Redrawn Diagram](#control-placement-on-your-redrawn-diagram)
- [Infrastructure as Code](#infrastructure-as-code)
- [Application](#application)
- [Customizing the Solution](#customizing-the-solution)
  - [Prerequisites for Customization](#prerequisites-for-customization)
    - [1. Clone the repository](#1-clone-the-repository)
    - [2. Run unit tests](#2-run-unit-tests)
    - [3. Validate infrastructure](#3-validate-infrastructure)
    - [4. Build and deploy](#4-build-and-deploy)
    - [5. Clean up](#5-clean-up)
- [Collection of operational metrics](#collection-of-operational-metrics)
- [Documentation](#documentation)
- [External Contributors](#external-contributors)
- [License](#license)

# Solution Overview

TaskBoard demonstrates a highly available, production-shaped web architecture on AWS. A small Node.js task tracker runs on Amazon EC2 instances in private subnets behind an internet-facing Application Load Balancer. Amazon CloudFront provides the public entry point, caches static assets from a private Amazon S3 bucket with Origin Access Control, terminates TLS, and injects a shared header that blocks direct access to the load balancer.

The solution spans two Availability Zones. Amazon Route 53 is optional: by default the CloudFront-provided domain name is used, so no domain, hosted zone or certificate is required. When a domain is configured, Route 53 alias records, an ACM certificate and a health check are created automatically.

For resilience and operations, the stack includes a Multi-AZ Amazon RDS MySQL 8.0 database with credentials in AWS Secrets Manager, a least-privilege IAM instance role, AWS Systems Manager Session Manager instead of SSH, a regional AWS WAF Web ACL with managed rules and rate limiting, and a CloudWatch dashboard with alarms delivered through Amazon SNS. Everything is provisioned with Terraform and checked in CI.

# Architecture Diagram

![TaskBoard architecture diagram](docs/diagrams/architecture.png)

_The diagram follows the AWS Solutions architecture-diagram style and uses the [official AWS Architecture Icons](https://aws.amazon.com/architecture/icons/). The editable source is [`docs/diagrams/architecture.html`](docs/diagrams/architecture.html); the SVG icon subset is in [`docs/diagrams/icons/`](docs/diagrams/icons/)._

Your redrawn diagram with the requested corrections applied is also included: [annotated draw.io HTML](docs/diagrams/user-architecture-annotated.html) and [rendered PNG](docs/diagrams/user-architecture-annotated.png). It renames the private subnets, adds route-table callouts, moves WAF to the ALB, and draws the Auto Scaling, CloudWatch and Session Manager annotations.

The numbered flow is:

1. Clients resolve the CloudFront domain, or an optional Route 53 alias when a custom domain is configured.
2. CloudFront terminates TLS, applies security headers and forwards dynamic requests to the ALB with an origin-verification header.
3. Static requests for `/static/*` are served from the private S3 bucket through Origin Access Control.
4. AWS WAF inspects requests at the regional ALB; the ALB security group accepts traffic only from CloudFront.
5. The ALB distributes requests to EC2 instances in private app subnets, using `/api/health` as the target health check.
6. The Auto Scaling group scales on CPU and requests per target, from two to six instances across two AZs.
7. Instances read configuration from Systems Manager Parameter Store and the database password from Secrets Manager, then connect to the private Multi-AZ RDS endpoint. Telemetry and logs flow to CloudWatch and SNS.

# Control Placement on Your Redrawn Diagram

If you redraw the architecture, keep the controls next to the resource they protect or manage. The complete overlay instructions are in [`docs/diagram-placement.md`](docs/diagram-placement.md); the short version is:

| Control | Draw it here | Label to add |
| --- | --- | --- |
| Public subnet route table | Next to the public subnet boundary | `0.0.0.0/0 → Internet Gateway` |
| Private app route tables | Next to the private app subnets | `0.0.0.0/0 → NAT gateway in the same AZ` |
| Private data route table | Next to the database subnets | `local routes only — no internet route` |
| NAT gateways | Inside the public subnets, one per AZ, each with an EIP | `NAT-A`, `NAT-B` |
| Auto Scaling group | Dashed box around the EC2 instances in the private app subnets | `min 2 · desired 2 · max 6` |
| Target tracking | Inside or beside the ASG box | `CPU target 55% · 180s warm-up` |
| Step scaling | Dashed arrow from CloudWatch alarm to the ASG | `RequestCountPerTarget > 800 → +1 / +2` |
| AWS WAF | Badge on the regional ALB, after the CloudFront arrow | `Regional WAFv2 Web ACL associated with ALB` |
| Session Manager | Arrow from operator → Systems Manager → private EC2 instances | `Bastion-free shell · no SSH · no port 22` |

Two common mistakes to avoid: NAT gateways belong in **public** subnets, and database subnets must have **no default route** to the internet. WAF belongs on the **ALB**, not on the instances; Session Manager is an **access path**, not a network hop through the ALB.

In the exported `Untitled Diagram.drawio.html`, the two middle rows and two bottom rows still say `Public Subnet`; rename them to **Private App Subnet** and **Private Data Subnet** respectively. Move the WAF icon from beside CloudFront down to the ALB, replace the single `AutoScailing Group` icon with a dashed box spanning both private app EC2 instances, and draw the Systems Manager arrow up to both instances. The full set of exact edits, including route-table labels and the duplicate Route 53 icon, is in [`docs/diagram-placement.md`](docs/diagram-placement.md#5-exact-edits-to-your-redrawn-diagram).

# Infrastructure as Code

The complete stack is a flat Terraform root configuration in [`source/terraform/`](source/terraform/). Modules are intentionally avoided so the architecture can be read top to bottom.

| Area | Files |
| --- | --- |
| Provider, variables, naming | [`versions.tf`](source/terraform/versions.tf), [`providers.tf`](source/terraform/providers.tf), [`variables.tf`](source/terraform/variables.tf), [`locals.tf`](source/terraform/locals.tf) |
| Networking | [`network.tf`](source/terraform/network.tf), [`security-groups.tf`](source/terraform/security-groups.tf), [`nacl.tf`](source/terraform/nacl.tf) |
| Edge and content | [`cloudfront.tf`](source/terraform/cloudfront.tf), [`s3.tf`](source/terraform/s3.tf), [`waf.tf`](source/terraform/waf.tf) |
| Load balancing and compute | [`alb.tf`](source/terraform/alb.tf), [`compute.tf`](source/terraform/compute.tf), [`iam.tf`](source/terraform/iam.tf) |
| Data and configuration | [`rds.tf`](source/terraform/rds.tf), [`ssm.tf`](source/terraform/ssm.tf) |
| Optional DNS | [`route53.tf`](source/terraform/route53.tf) |
| Observability | [`monitoring.tf`](source/terraform/monitoring.tf) |
| Outputs | [`outputs.tf`](source/terraform/outputs.tf) |

The configuration uses provider version constraints, a lock file, validation checks for the two-AZ and DNS-variable requirements, and a GitHub Actions workflow that runs `terraform fmt`, `terraform validate`, application tests and shell syntax checks. `terraform apply` is deliberately a manual, reviewed step.

# Application

The TaskBoard application is a small Express service in [`source/app/`](source/app/). It renders a server-side HTML page, exposes task CRUD endpoints, and provides `/api/health` for the ALB and `/api/info` for deployment verification. It reads runtime configuration from Parameter Store and database credentials from Secrets Manager using the instance role. Static assets are kept in [`source/static/`](source/static/) so the strict Content Security Policy needs no inline scripts or styles.

The unit tests use Node's built-in test runner and inject fake database and identity dependencies, so they run without AWS credentials or a database.

# Customizing the Solution

Each area has its own source directory. Start with [`docs/architecture.md`](docs/architecture.md) for the service-by-service design, then use the [deployment guide](docs/deployment-guide.md) for end-to-end instructions.

## Prerequisites for Customization

- Terraform 1.5 or newer (validated with 1.9.8)
- Node.js 20 or newer and npm
- AWS CLI configured with credentials that can create VPC, EC2, ALB, RDS, S3, CloudFront, WAF, IAM, SSM, CloudWatch, SNS and Budgets resources
- An AWS Region with at least two Availability Zones
- An email address to confirm the SNS alarm subscription

### 1. Clone the repository

```bash
git clone https://github.com/Fedfed-1/aws-scalable-web-app.git
cd aws-scalable-web-app
export MAIN_DIRECTORY=$PWD
```

### 2. Run unit tests

After changing the application, run the unit tests:

```bash
cd $MAIN_DIRECTORY/source/app
npm ci
npm test
```

`./scripts/validate.sh` from the repository root runs all offline checks: Terraform formatting and validation, shell syntax, and the Node tests.

### 3. Validate infrastructure

```bash
cd $MAIN_DIRECTORY/source/terraform
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
```

These commands do not require AWS credentials and do not create resources.

### 4. Build and deploy

```bash
cd $MAIN_DIRECTORY/source/terraform
cp terraform.tfvars.example terraform.tfvars
# Set alarm_email_addresses = ["you@example.com"] in terraform.tfvars
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

Verify the deployment:

```bash
terraform output app_url
terraform output health_check_url
curl -fsS "$(terraform output -raw health_check_url)"
```

_Note:_

- **Deploying the default configuration creates billable resources.** See [cost-estimate.md](docs/cost-estimate.md); the estimate is roughly $130–170 per month in `us-east-1`.
- **MY_EMAIL**: replace the example alarm email with an address you can access, then confirm the SNS subscription.
- **Custom domain (optional)**: set both `domain_name` and `hosted_zone_id` to enable ACM, Route 53 aliases and the health check. Leave both empty to use the CloudFront domain.
- **Direct origin debugging (optional)**: set `alb_allow_public_access = true` and `enable_origin_secret = false`; keep the defaults in normal use.
- **Region**: change `aws_region` in `terraform.tfvars` if you do not want `us-east-1`.

### 5. Clean up

```bash
cd $MAIN_DIRECTORY/source/terraform
# If you want the database removed:
#   set rds_deletion_protection = false in terraform.tfvars and apply first
terraform destroy
```

Keep `rds_skip_final_snapshot = false` to retain a final snapshot, and set `force_destroy_buckets = true` only if you intend to empty the S3 buckets during cleanup.

# Collection of operational metrics

This solution does not send custom operational metrics to AWS. The resources deployed in your account emit standard Amazon CloudWatch metrics, logs and alarms, and all of those remain inside your account. The optional AWS Budget sends cost notifications to the email list you configure. The GitHub Actions workflow performs validation only and does not deploy or collect telemetry.

# Documentation

- [Architecture](docs/architecture.md) — request flow, subnet layout, scaling, data tier, edge and failure domains
- [Diagram placement guide](docs/diagram-placement.md) — where to draw route tables, NAT, ASG policies, WAF and Session Manager
- [Deployment guide](docs/deployment-guide.md) — prerequisites, apply, verify, custom domain and teardown
- [Operations runbook](docs/operations-runbook.md) — health checks, logs, Session Manager, scaling, incidents and cleanup
- [Security](docs/security.md) — identity, network, data, edge and application controls
- [Cost estimate](docs/cost-estimate.md) — itemized monthly estimate and savings levers
- [Testing and validation](docs/testing-and-validation.md) — automated and manual checks
- [Design decisions](docs/design-decisions.md) — choices, alternatives and trade-offs
- [Changelog](CHANGELOG.md), [Contributing](CONTRIBUTING.md) and [Security policy](SECURITY.md)

# External Contributors

No external contributors yet. Contributions are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md).

# License

Copyright (c) 2026 TaskBoard contributors  
SPDX-License-Identifier: MIT. See [LICENSE](LICENSE).
