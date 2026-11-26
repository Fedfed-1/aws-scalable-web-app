# Changelog

All notable changes to this project are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses semantic versioning.

## [Unreleased]

### Added

- Annotated copy of the redrawn draw.io diagram with corrected subnet labels, route-table callouts, WAF-on-ALB placement, ASG/scaling notes and Session Manager arrows (`docs/diagrams/user-architecture-annotated.html` and `.png`)

### Changed

- Added `docs/diagram-placement.md` with exact placement instructions for route tables, NAT gateways, Auto Scaling policies, WAF and Session Manager, including corrections to the exported draw.io diagram
- Rewrote the README architecture and documentation sections around the control-placement guide
- Clarified the subnet/route-table matrix and WAF/Session Manager placement in the architecture, security and operations documents
- Redrew the architecture diagram in the AWS Solutions diagram style: pastel group boxes, compact service icons and numbered connectors
- Replaced the hand-drawn diagram glyphs with the official AWS Architecture Icons and regenerated `docs/diagrams/architecture.png`
- Restructured the README to follow the AWS Solutions repository format
- Documented the icon subset and its source in `docs/diagrams/icons/README.md`

## [1.0.0] - 2026-11-26

### Added

- Terraform reference architecture for a two-AZ VPC with public, private application, and private data subnet tiers, NAT gateways, security groups, and NACLs
- Internet-facing Application Load Balancer with a private-subnet EC2 Auto Scaling group, launch template, health checks, CPU target tracking, and request-count step scaling
- CloudFront distribution with OAC-backed private S3 static origin, security headers policy, and automatic static invalidation
- Regional AWS WAFv2 Web ACL with four managed rule groups and a per-client rate limit, attached to the ALB
- Multi-AZ RDS MySQL 8.0 with encrypted storage, backups, storage autoscaling, Performance Insights, deletion protection, and Secrets Manager credentials
- Systems Manager Session Manager and Parameter Store-based runtime configuration; no SSH or bastion
- CloudWatch dashboard, ten alarms, SNS notifications, application/WAF/VPC flow logs, and an AWS Budget
- Optional Route 53, ACM, alias records, and health check behind `domain_name` and `hosted_zone_id`
- Node.js/Express TaskBoard application with a server-rendered UI, task CRUD API, health/info endpoints, structured logs, and eight unit tests
- Editable HTML architecture diagram and rendered PNG
- Deployment guide, architecture notes, operations runbook, security notes, cost estimate, testing record, and design decisions
- GitHub Actions workflow for formatting, Terraform validation, application tests, and shell syntax checks
