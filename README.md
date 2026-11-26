# TaskBoard — Scalable Web Application on AWS

A production-shaped reference architecture for an AWS Solutions Architect – Associate capstone: a small Node.js task tracker running on EC2 instances behind an Application Load Balancer and CloudFront, with a Multi-AZ MySQL database, layered security, and full observability. The entire stack is defined in Terraform and can be reviewed, validated, and deployed without any manual console steps.

![TaskBoard architecture](docs/diagrams/architecture.png)

The diagram uses the [official AWS Architecture Icons](https://aws.amazon.com/architecture/icons/); the SVG subset and source details are in [`docs/diagrams/icons/`](docs/diagrams/icons/).

> **This repository is a reference implementation, not a deployed service.** It includes the architecture, infrastructure code, application code, and runbooks. No AWS account or live URL is required to review it. Deploying the default configuration creates billable resources — see [cost estimate](docs/cost-estimate.md).

## Table of contents

- [What this solution demonstrates](#what-this-solution-demonstrates)
- [Architecture at a glance](#architecture-at-a-glance)
- [Repository structure](#repository-structure)
- [Quick start](#quick-start)
- [Documentation](#documentation)
- [Defaults and guardrails](#defaults-and-guardrails)
- [Cost](#cost)
- [Security](#security)
- [License](#license)

## What this solution demonstrates

| Area | Implementation |
| --- | --- |
| High availability | Two Availability Zones, two public/private/data subnet tiers, ALB and NAT gateways in both AZs |
| Elasticity | Auto Scaling group (2–6 instances) with CPU target tracking and ALB request-count step scaling |
| Global delivery | CloudFront distribution, TLS termination, managed cache policies, private S3 static origin with Origin Access Control |
| Data | Amazon RDS MySQL 8.0 Multi-AZ with encryption, automated backups, storage autoscaling, and Secrets Manager credentials |
| Edge security | Regional AWS WAF with OWASP managed rule groups, IP reputation, and per-client rate limiting; CloudFront-only ALB origin |
| Access control | Least-privilege security groups, NACLs, IMDSv2, no SSH, no public IPs on EC2 or RDS |
| Operations | Systems Manager Session Manager and Parameter Store, CloudWatch dashboard, ten alarms, SNS notifications, VPC flow logs, WAF logs, AWS Budget |
| Infrastructure as code | Flat Terraform root configuration with validation preconditions, lock file, and CI checks |

The application itself is deliberately small: an Express API with a task CRUD endpoints, a server-rendered HTML UI, a health endpoint used by the load balancer, and structured JSON logging. It exists to make the infrastructure observable and testable, not to be a product.

## Architecture at a glance

1. A viewer requests the public URL. Route 53 resolves it only when a custom domain is configured; otherwise the CloudFront DNS name is used directly.
2. CloudFront terminates TLS, applies security headers, serves `/static/*` from a private S3 bucket through OAC, and forwards dynamic requests to the ALB origin.
3. The ALB is in public subnets and is protected by AWS WAF. Its security group accepts traffic from the CloudFront origin-facing prefix list, and its listener requires a shared `X-Origin-Verify` header injected by CloudFront. Direct ALB access returns 403 by default.
4. The ALB distributes requests to EC2 instances in private application subnets. The Auto Scaling group replaces unhealthy instances and scales on CPU and requests per target.
5. Instances read configuration from Parameter Store and database credentials from Secrets Manager using their instance role, then connect to the private Multi-AZ RDS endpoint.
6. Outbound 443 traffic (packages, SSM, Secrets Manager, CloudWatch) flows through NAT gateways; no instance has a public IP or an inbound SSH rule.

The full diagram source is [`docs/diagrams/architecture.html`](docs/diagrams/architecture.html). The PNG is generated from it with a headless browser so the diagram stays editable in version control.

## Repository structure

```text
.
├── docs/
│   ├── architecture.md             # Detailed service-by-service walkthrough
│   ├── deployment-guide.md         # Prerequisites, apply, verify, teardown
│   ├── operations-runbook.md       # Day-2 procedures and failure response
│   ├── security.md                 # Security controls and threat model
│   ├── cost-estimate.md            # Monthly on-demand cost breakdown
│   ├── testing-and-validation.md   # What is tested and how to reproduce it
│   ├── design-decisions.md         # Choices, alternatives, and trade-offs
│   └── diagrams/
│       ├── architecture.html       # Editable diagram source
│       ├── architecture.png        # Rendered diagram embedded above
│       └── icons/                  # Official AWS Architecture Icons used by the diagram
├── scripts/
│   ├── validate.sh                 # Local formatting, syntax, and unit checks
│   └── smoke-test.sh               # Local HTTP checks against the Express app
├── source/
│   ├── app/                        # Node.js / Express application and tests
│   ├── static/                     # CSS, browser JavaScript, favicon
│   └── terraform/                  # Flat root configuration (all AWS resources)
└── .github/workflows/validate.yml  # CI: fmt, validate, npm test, shell syntax
```

## Quick start

```bash
git clone <this-repository-url>
cd taskboard-aws

# Application tests (no AWS account needed)
cd source/app && npm ci && npm test && cd ../..

# Infrastructure syntax validation (no credentials needed)
cd source/terraform
terraform init -backend=false
terraform fmt -check -recursive
terraform validate
```

To deploy, copy `source/terraform/terraform.tfvars.example` to `terraform.tfvars`, set your alarm email, configure AWS credentials, then follow the [deployment guide](docs/deployment-guide.md). The default configuration uses the CloudFront URL — no domain or Route 53 hosted zone is required.

## Documentation

- [Architecture](docs/architecture.md) — request flow, subnet layout, scaling, data tier, edge, and failure domains
- [Deployment guide](docs/deployment-guide.md) — from a clean checkout to a verified stack, including optional custom domain
- [Operations runbook](docs/operations-runbook.md) — health checks, log locations, scaling, deployments, incident response, teardown
- [Security](docs/security.md) — identity, network, data, edge, and application controls
- [Cost estimate](docs/cost-estimate.md) — itemized monthly estimate and savings levers
- [Testing and validation](docs/testing-and-validation.md) — automated checks performed in this repository
- [Design decisions](docs/design-decisions.md) — why each major choice was made

## Defaults and guardrails

| Setting | Default | Reason |
| --- | --- | --- |
| `single_nat_gateway` | `false` | NAT redundancy across both AZs |
| `asg_min_size` / `desired` / `max` | `2 / 2 / 6` | Always at least one instance per AZ |
| `rds_instance_class` | `db.t4g.micro` | Smallest Multi-AZ-capable current generation class |
| `rds_deletion_protection` | `true` | Prevents accidental database destruction |
| `rds_skip_final_snapshot` | `false` | Keeps a final snapshot on destroy |
| `enable_origin_secret` | `true` | Blocks direct-to-ALB requests |
| `cloudfront_price_class` | `PriceClass_100` | Lowest-cost US/Europe edge coverage |
| `domain_name` / `hosted_zone_id` | empty | Uses the CloudFront-provided domain |
| `force_destroy_buckets` | `false` | Protects S3 content from accidental deletion |

Two Terraform `check` blocks fail validation early if fewer than two AZs are available or if only one of `domain_name` / `hosted_zone_id` is set.

## Cost

The default stack is not free tier. A realistic on-demand estimate for `us-east-1` is **$130–170 per month**, dominated by Multi-AZ RDS and the two NAT gateways. The deployment creates an AWS Budget with 80% and 100% actual-cost alerts when an email address is configured. See [cost-estimate.md](docs/cost-estimate.md) for the breakdown and options that reduce spend.

## Security

No credentials are stored in the repository. RDS generates the master password in Secrets Manager and rotates it; instances assume an IAM instance role with narrowly scoped read permissions; user data contains only non-secret configuration. IMDSv2 is required, the root volume is encrypted, all S3 buckets are private and encrypted, and the application sets a strict Content Security Policy. See [security.md](docs/security.md).

## License

MIT — see [LICENSE](LICENSE). Contributions are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md). Report security issues privately as described in [SECURITY.md](SECURITY.md).
