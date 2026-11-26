# Design decisions

Short architecture decision records for the choices that are not obvious from the code.

## Table of contents

- [Terraform flat root, no modules](#terraform-flat-root-no-modules)
- [CloudFront in front of the ALB](#cloudfront-in-front-of-the-alb)
- [CloudFront-only ALB origin](#cloudfront-only-alb-origin)
- [WAF on the regional ALB](#waf-on-the-regional-alb)
- [Public ALB, private instances and database](#public-alb-private-instances-and-database)
- [Two NAT gateways by default](#two-nat-gateways-by-default)
- [Multi-AZ RDS with managed secrets](#multi-az-rds-with-managed-secrets)
- [Two scaling signals](#two-scaling-signals)
- [Session Manager instead of a bastion](#session-manager-instead-of-a-bastion)
- [Small Express app instead of a framework](#small-express-app-instead-of-a-framework)
- [Route 53 disabled by default](#route-53-disabled-by-default)
- [Security groups and NACLs together](#security-groups-and-nacls-together)
- [What was deliberately omitted](#what-was-deliberately-omitted)

## Terraform flat root, no modules

**Decision.** Keep all infrastructure in `source/terraform/*.tf` rather than building a module library.

**Why.** This is a capstone meant to be read top to bottom. A single root makes it easy to trace a resource from variable to output without navigating module interfaces. File names group concerns (network, compute, data, edge, monitoring).

**Trade-off.** Reuse across projects is harder. If this pattern were used for multiple applications, the network/WAF/observability blocks would become shared modules with explicit inputs and outputs.

## CloudFront in front of the ALB

**Decision.** Put a CloudFront distribution in front of a regional ALB, with static assets in S3 behind OAC.

**Why.** It demonstrates edge caching, TLS termination, security headers, global acceleration, and a private static origin — all core SAA topics — without introducing a second compute model. The ALB still handles dynamic routing and health checks.

**Trade-off.** Viewers connect over HTTPS to CloudFront, but CloudFront talks HTTP to the ALB. That is acceptable inside the VPC and is locked down by the origin header and prefix list. End-to-end TLS is listed as a production follow-up in `security.md`.

## CloudFront-only ALB origin

**Decision.** Restrict the ALB security group to the CloudFront origin-facing prefix list and require a Terraform-generated `X-Origin-Verify` header on the listener.

**Why.** A public ALB DNS name is otherwise directly reachable, bypassing CloudFront caching and WAF-independent controls. Two independent mechanisms prevent that: network source restriction and an application-layer shared secret.

**Trade-off.** Direct debugging requires temporarily enabling `alb_allow_public_access` and disabling `enable_origin_secret`. Both are explicit variables so the change is visible in tfvars and plan output.

## WAF on the regional ALB

**Decision.** Attach a regional WAFv2 Web ACL to the ALB rather than using CloudFront WAF.

**Why.** Regional WAF can inspect the ALB' traffic, supports the same managed rule groups, and is a common exam configuration. Keeping WAF at the ALB also protects any future non-CloudFront internal entry point.

**Trade-off.** WAF runs after CloudFront edge caching. Static assets served from S3 do not pass through the regional WAF, so header policies at CloudFront cover that path.

## Public ALB, private instances and database

**Decision.** ALB nodes live in public subnets; EC2 and RDS live in private subnets.

**Why.** It is the standard three-tier AWS pattern: internet-facing entry point, isolated compute, isolated data. Instances cannot be contacted directly from the internet, and the database has no public endpoint.

**Trade-off.** Instances need NAT for outbound AWS API calls. That is why NAT gateways are part of the design.

## Two NAT gateways by default

**Decision.** One NAT gateway per AZ (`single_nat_gateway = false`), costing roughly $33/month more than one.

**Why.** A single NAT gateway makes the other AZ dependent on a different AZ for egress. Since the capstone claims high availability, the redundancy is part of the design rather than an optimization.

**Trade-off.** Cost. The variable allows a deliberate downgrade for short-lived demos.

## Multi-AZ RDS with managed secrets

**Decision.** MySQL 8.0 Multi-AZ `db.t4g.micro`, encrypted storage, Secrets Manager-generated password, deletion protection and final snapshot.

**Why.** It demonstrates synchronous standby, automatic failover, backup/restore concepts, and secret management without hardcoding credentials. Defaults protect against accidental destruction.

**Trade-off.** Multi-AZ roughly doubles database compute cost. `db.t4g.micro` is the smallest current-generation Multi-AZ-capable class, so the capstone remains affordable.

## Two scaling signals

**Decision.** CPU target tracking plus a request-per-target step alarm.

**Why.** CPU alone reacts late for I/O-bound web workloads; request count per target catches load growth earlier. Together they demonstrate both built-in policy types from the SAA blueprint.

**Trade-off.** More moving parts and two alarms to explain. The step policy is bound to the CloudWatch alarm action, not an ASG scheduled action, so it only fires when the alarm transitions.

## Session Manager instead of a bastion

**Decision.** No EC2 key pair, no bastion, no inbound port 22. The instance role includes SSM Session Manager permissions.

**Why.** It removes an entire attack surface and a whole class of key management problems, while still giving operators a shell for debugging. It also demonstrates Systems Manager, a core SAA service.

**Trade-off.** Operators need SSM permissions and network access to AWS APIs; the instances need outbound 443 through NAT.

## Small Express app instead of a framework

**Decision.** A single Express service with a server-rendered HTML page and a handful of JSON endpoints.

**Why.** The infrastructure is the subject. A small app makes health checks, scaling, database connectivity, and deploys observable without the noise of a large application.

**Trade-off.** No user authentication, no multi-service architecture, and no container orchestration. Those would distract from the intended learning goals.

## Route 53 disabled by default

**Decision.** `domain_name` and `hosted_zone_id` are empty by default; all DNS/ACM/health-check resources are conditional.

**Why.** The repository should be deployable by anyone who does not own a domain or hosted zone. The CloudFront-provided domain still exercises HTTPS and global delivery. A Terraform `check` block prevents a half-configured DNS setup.

**Trade-off.** The optional code path is not exercised by a default deployment, so reviewers must read the conditional resources to see it.

## Security groups and NACLs together

**Decision.** Use stateful security groups as the primary control and stateless NACLs as an explicit second layer.

**Why.** It demonstrates both constructs and the difference between them, which is a frequent exam topic. NACL rules are written out rather than relying on defaults so the intent is visible.

**Trade-off.** More configuration and more chances for a misconfigured deny rule. The NACLs are permissive on ephemeral ports and restrictive on service ports, matching standard guidance.

## What was deliberately omitted

- **CloudTrail, GuardDuty, Security Hub, Config** — account-level services outside a single stack's scope; listed as follow-ups in `security.md`
- **ECS/EKS/Lambda** — the capstone targets EC2/ALB/ASG specifically
- **Remote Terraform state** — a local backend keeps the example self-contained; add an S3 backend before team use
- **Blue/green deploys** — rolling instance refresh with automatic rollback is sufficient for the demo
- **Automated `terraform apply` in CI** — apply stays a deliberate, reviewed manual step
- **CloudFront WAF** — WAF is attached at the ALB as described above
