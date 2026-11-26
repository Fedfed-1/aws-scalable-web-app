# Security

TaskBoard follows a defence-in-depth model: no single control is assumed to be sufficient. This document describes the controls and how to verify them.

## Table of contents

- [Identity and secrets](#identity-and-secrets)
- [Network controls](#network-controls)
- [Edge and WAF](#edge-and-waf)
- [Data protection](#data-protection)
- [Application controls](#application-controls)
- [Logging and detection](#logging-and-detection)
- [Threat model notes](#threat-model-notes)
- [Known limitations](#known-limitations)

## Identity and secrets

- **No long-lived keys in the repository or on disk.** RDS generates the master password and stores it in Secrets Manager with rotation managed by RDS. The instance role reads the secret at startup.
- **Least-privilege instance role.** It can read only the SSM parameters under `/<project>-<environment>/*` and the AL2023 AMI parameter, the specific RDS secret, the two S3 buckets, CloudWatch Logs/metrics, and the SSM Session Manager actions. It cannot write to S3, modify IAM, or read other secrets.
- **IMDSv2 required** with `http_tokens = "required"` and a hop limit of 1, which blocks the common SSRF-to-credentials path.
- **No SSH.** No key pair is created or referenced. Interactive access uses Systems Manager Session Manager, which is authenticated and authorized through IAM. On the diagram, this is an operator → Systems Manager → private EC2 arrow, not an inbound network path.
- **User data contains no secrets** — only the SSM prefix, bucket names, port, and log group names. Environment variables are written to a root-owned `0600` file at boot.

## Network controls

| Boundary | Control |
| --- | --- |
| Internet → VPC | Internet gateway; only public subnets have routes to it |
| Internet → ALB | Security group ingress from the CloudFront origin-facing prefix list on port 80 only; optional temporary public rule for testing |
| ALB → instances | Security group referencing the ALB group on the application port only |
| Instances → RDS | Security group referencing the instance group on port 3306 only; database subnets have no internet route |
| Instance egress | HTTPS to `0.0.0.0/0` through NAT for AWS APIs and packages; DNS/UDP 53 to the VPC resolver; NTP to Amazon Time Sync |
| Subnet-level | NACLs provide stateless allow lists as a coarse second layer |
| S3 | Gateway VPC endpoint with a policy limiting endpoint use to the artifact bucket; all buckets block public access |

Public subnets contain only the ALB nodes and NAT gateways. EC2 instances and RDS have no public IP addresses.

## Edge and WAF

- CloudFront is the only supported public entry point. A custom origin header (`X-Origin-Verify`, 32 random characters generated at plan time) is injected by CloudFront and required by an ALB listener rule; direct requests receive 403.
- The ALB security group also restricts source IPs to the AWS-managed CloudFront origin-facing prefix list, so a direct request fails even before the listener rule.
- WAFv2 at the ALB runs the Common, Known Bad Inputs, IP Reputation, and SQLi managed rule groups plus a rate-based rule. Sampled requests are enabled for investigation. Draw WAF on the ALB, not beside CloudFront; static S3 responses do not traverse the regional Web ACL.
- Response headers enforce HSTS (one year, include subdomains, preload), CSP with no inline scripts or styles, `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, and a strict referrer policy. `Server` and `X-Powered-By` are removed.
- TLS is terminated at CloudFront. The ALB origin uses HTTP inside the VPC, and only CloudFront can reach it.

## Data protection

- RDS storage, EBS root volumes, and S3 objects are encrypted at rest. S3 buckets are private, versioned, and access-log-capable.
- Automated backups with seven-day retention; deletion protection and final snapshots prevent accidental data loss.
- The application uses parameterized SQL queries through `mysql2`, avoiding string concatenation for user input.
- Secrets Manager rotation means the application must fetch credentials at startup rather than caching them indefinitely.

## Application controls

- Express `helmet` sets security headers in addition to the CloudFront policy.
- Strict CSP: `default-src 'self'`, no inline scripts or styles, `frame-ancestors 'none'`, `object-src 'none'`.
- Input validation on task endpoints: title length 1–120 characters, status limited to `todo`, `in_progress`, `done`, numeric positive IDs.
- Application-level rate limits: 120 reads and 30 writes per minute per client (`express-rate-limit`), in addition to the WAF rate rule.
- JSON body limit of 16 KB.
- Errors return generic messages; details go to structured logs, not the response body.

## Logging and detection

- CloudWatch Logs: application, WAF, and VPC flow logs with 30-day retention; WAF logs redact the `Authorization` header.
- ALB access logs in a private S3 bucket with a 90-day lifecycle.
- One dashboard and ten alarms cover availability, latency, capacity, database health, WAF activity, NAT errors, and scaling pressure.
- SNS notifications (email) for alarm transitions and recovery; AWS Budget notifications at 80% and 100% of the monthly threshold.
- VPC flow logs record accepted and rejected traffic for incident investigation.

## Threat model notes

| Threat | Mitigation |
| --- | --- |
| SQL injection | Parameterized queries + WAF SQLi managed rules |
| Cross-site scripting | CSP, no inline scripts, escaped HTML rendering, WAF common rules |
| Credential theft via SSRF | IMDSv2 with hop limit 1, instance role scoped to one secret/prefix |
| Direct origin bypass | CloudFront prefix list SG + origin verification header |
| Volumetric request abuse | WAF rate rule and app-level rate limits behind CloudFront |
| Brute force / scanning | WAF IP reputation, rate limiting, no SSH surface |
| Data exfiltration | Private subnets, egress via NAT, S3 endpoint policy, flow logs |
| Accidental destruction | RDS deletion protection, final snapshot, bucket protection by default |

## Known limitations

This is a capstone reference architecture, not a compliance-ready production system. Before using it for real workloads, consider:

- Enable CloudTrail (organization or account level), GuardDuty, Security Hub, and AWS Config for continuous auditing.
- Send Session Manager session logs to S3 and require IAM conditions such as MFA or session duration.
- Add TLS end-to-end (HTTPS from CloudFront to the ALB with an ACM certificate in the region) if your policy requires it. Current design terminates TLS at CloudFront and uses HTTP inside the VPC.
- Set the WAF to `Count` mode first in a real deployment to tune managed rules against legitimate traffic before switching to `Block`.
- Add secret rotation verification in the app (re-fetch on 1045/access-denied errors) if longer-lived processes are used.
- Replace `db.t4g.micro` and single-NAT defaults with appropriately sized, Multi-AZ production choices; a single NAT gateway is an availability trade-off, not a security control.
