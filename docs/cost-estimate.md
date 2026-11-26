# Cost estimate

Estimates are on-demand `us-east-1` prices at the time of writing, for a full month (730 hours). They are order-of-magnitude figures for budgeting, not a quote. Use the AWS Pricing Calculator with your account's discounts for exact numbers.

## Default configuration

| Resource | Quantity | Unit cost (approx.) | Monthly estimate |
| --- | --- | --- | --- |
| EC2 `t3.micro` (app) | 2 instances × 730 h | $0.0104/h | $15.20 |
| EBS gp3 encrypted root | 2 × 20 GiB | $0.08/GiB-month | $3.20 |
| RDS MySQL `db.t4g.micro` Multi-AZ | 2 × 730 h | $0.024/h per instance | $35.00 |
| RDS gp3 storage | 20 GiB | $0.115/GiB-month | $2.30 |
| RDS automated backups | 20 GiB included | $0 + beyond 20 GiB charged | $0.00 |
| Performance Insights | 7-day retention | Free tier | $0.00 |
| NAT gateways | 2 × 730 h | $0.045/h | $65.70 |
| NAT data processing | 10 GiB/month | $0.045/GiB | $0.45 |
| Application Load Balancer | 1 × 730 h | $0.0225/h | $16.43 |
| ALB LCU | ~2 LCU | $0.008/h per LCU | $11.68 |
| CloudFront | 100 GiB out + 2M requests | Tiered | ~$10.00 |
| WAF | 1 Web ACL + 5 rules | $5 + $1/rule/month | $10.00 |
| WAF requests | 2M/month | $0.60 per million | $1.20 |
| S3 | Two buckets, small objects and logs | Negligible | ~$1.00 |
| CloudWatch Logs | ~5 GiB ingest | $0.50/GiB | ~$2.50 |
| CloudWatch dashboards/alarms | 1 dashboard + 10 alarms | First 10 alarms free | ~$3.00 |
| SNS notifications | Low volume | Free tier | $0.00 |
| Route 53 / ACM | Disabled by default | — | $0.00 |
| AWS Budget | One budget | First 2 budgets free | $0.00 |
| **Total** | | | **~$177** |

A low-traffic month lands around **$130–170**; the spread comes from ALB LCUs, CloudFront data transfer, and log volume. The estimate assumes no free-tier credits and no reserved instances or Savings Plans.

## What dominates the bill

1. **NAT gateways (~$66/month).** Two are needed for AZ redundancy. They are the single biggest lever after the database.
2. **Multi-AZ RDS (~$37/month).** Doubling compute is intentional for the capstone's high-availability requirement.
3. **ALB (~$28/month).** Fixed hourly charge plus LCUs.
4. **WAF (~$11/month).** Fixed ACL and rule charges dominate at low traffic.

## Savings levers

| Change | Approximate saving | Trade-off |
| --- | --- | --- |
| `single_nat_gateway = true` | ~$33/month | AZ with failed NAT loses outbound internet |
| `rds_performance_insights = false` | $0 at current tier | No free 7-day performance history |
| `enable_vpc_flow_logs = false` | ~$2–5/month | Lose network-level forensic data |
| `cloudfront_price_class` stays `PriceClass_100` | Included above | Wider edge coverage costs more |
| Stop instances outside demo hours | Up to ~$15/month | ASG can scale back up, but not instantaneously |
| `asg_min_size = 1` | ~$7.60/month | No longer one instance per AZ; violates the HA design |
| Delete the stack when not in use | Up to ~$177/month | No running environment |

Do not reduce `asg_min_size` or switch to single-AZ RDS if the goal is to demonstrate a highly available architecture.

## Budget guardrail

With `alarm_email_addresses` set, Terraform creates a monthly cost budget (`monthly_budget_usd`, default 150) with notifications at 80% actual, 100% actual, and 100% forecasted. Confirm the SNS email subscription during deployment. The budget sends notifications only — it does not enforce a hard cap. Set an AWS Budgets action or Service Control Policy separately if enforcement is required.
