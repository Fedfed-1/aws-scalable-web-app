# Operations runbook

Day-to-day procedures for the deployed stack. All commands assume AWS credentials and the Terraform working directory at `source/terraform` unless stated otherwise.

## Table of contents

- [Find the stack](#find-the-stack)
- [Health and status checks](#health-and-status-checks)
- [Logs](#logs)
- [Instance access without SSH](#instance-access-without-ssh)
- [Deploy an application change](#deploy-an-application-change)
- [Scale manually](#scale-manually)
- [Database operations](#database-operations)
- [WAF and attack response](#waf-and-attack-response)
- [CloudFront cache invalidation](#cloudfront-cache-invalidation)
- [Alarm response](#alarm-response)
- [Routine teardown](#routine-teardown)

## Find the stack

```bash
terraform output app_url
terraform output health_check_url
terraform output cloudfront_domain_name
terraform output alb_dns_name
terraform output autoscaling_group_name
terraform output database_endpoint
terraform output alerts_topic_arn
terraform output dashboard_name
```

Resource names use the prefix `<project_name>-<environment>` (default `taskboard-prod`).

## Health and status checks

```bash
# Public health through CloudFront
curl -fsS "$(terraform output -raw health_check_url)" | jq

# App info including serving instance and version
curl -fsS "$(terraform output -raw app_url)/api/info" | jq

# ASG / target health
aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names "$(terraform output -raw autoscaling_group_name)" \
  --query 'AutoScalingGroups[0].{Desired:DesiredCapacity,InService:Instances[?LifecycleState==`InService`] | length(.)}'

aws elbv2 describe-target-health \
  --target-group-arn "$(terraform output -raw target_group_arn)"
```

A healthy response includes `database: "ok"`, `status: "healthy"`, the instance ID/AZ from IMDSv2, and the deployed app version.

## Logs

| Source | Location |
| --- | --- |
| Application JSON logs | CloudWatch Logs group `/aws/ec2/taskboard-prod/app`, stream per instance ID |
| ALB access logs | Private artifacts S3 bucket, prefix `alb-logs/` |
| WAF logs | CloudWatch Logs group `aws-waf-logs-taskboard-prod` |
| VPC flow logs | CloudWatch Logs group `/aws/vpc/taskboard-prod/flow-logs` |
| RDS logs | RDS console → DB instance → Logs (error, slow query, audit as configured) |
| SSM command history | Systems Manager → Session Manager / Run Command |

Useful queries:

```bash
aws logs tail /aws/ec2/taskboard-prod/app --follow
aws logs tail aws-waf-logs-taskboard-prod --since 1h
aws s3 ls s3://$(terraform output -raw artifacts_bucket_name)/alb-logs/ --recursive | tail
```

The app emits a request ID on every response (`X-Request-Id`) and includes it in structured logs, so a user-reported request ID can be matched to an application log entry.

## Instance access without SSH

There is no bastion host and no inbound SSH rule. In the architecture diagram this is the dashed arrow from the Systems Manager icon to the EC2 instances in the private app subnets; instances reach the service over outbound HTTPS 443 via NAT. Use Session Manager:

```bash
aws ssm start-session --target <instance-id>
# or: AWS Console → Systems Manager → Session Manager → Start session
```

Session activity can be logged to S3/CloudWatch by enabling Session Manager preferences at the account level. The instance role already includes the required SSM permissions.

To run a command on all instances:

```bash
aws ssm send-command \
  --document-name "AWS-RunShellScript" \
  --parameters 'commands=["curl -fsS http://localhost:3000/api/health"]' \
  --targets "Key=tag:aws:autoscaling:groupName,Values=$(terraform output -raw autoscaling_group_name)"
```

## Deploy an application change

1. Edit files under `source/app` or `source/static`.
2. Run `npm test` in `source/app`.
3. In `source/terraform`, run `terraform plan`. The `archive_file` data source produces a new content hash, which becomes the launch template `app_version` and triggers a rolling instance refresh.
4. Apply. The ASG replaces instances in batches with `min_healthy_percentage = 50` and `auto_rollback = true`. Static assets upload to S3 and a `/static/*` invalidation is triggered when their content hash changes.
5. Verify `/api/info` reports the new version from more than one instance.

Do not edit files directly on an instance; instance refresh will overwrite them.

## Scale manually

```bash
aws autoscaling set-desired-capacity \
  --auto-scaling-group-name "$(terraform output -raw autoscaling_group_name)" \
  --desired-capacity 4
```

Permanent changes belong in `terraform.tfvars` followed by `terraform apply`. Manual changes will be reconciled on the next apply that touches the ASG.

Scaling policies:

- CPU target tracking holds average CPU near 55% (180s warm-up).
- `RequestCountPerTarget` above 800 triggers the CloudWatch alarm that invokes the step-out policy (+1 instance, +2 above 1200). Check the alarm named `<project>-<environment>-high-requests-per-target` in CloudWatch.

## Database operations

- **Credentials:** the master password is in Secrets Manager at the ARN from `terraform output database_secret_arn`. Applications read it at startup; humans should use the console or `aws secretsmanager get-secret-value` rather than hardcoding it.
- **Failover test:** RDS → Databases → select the instance → Actions → Reboot with failover. Expect a short write interruption; verify the app recovers and `/api/health` returns healthy. Schedule this in a maintenance window.
- **Storage:** autoscaling grows storage up to `rds_max_allocated_storage` (default 100 GiB). The alarm `<prefix>-rds-free-storage` fires below 5 GiB.
- **Backups:** seven-day automated backups by default. A final snapshot named from `terraform output database_final_snapshot_identifier` is created on destroy unless skipped.
- **Schema:** the app creates its table and seed rows idempotently on startup. Schema changes should be backward compatible so old and new app versions can run together during instance refresh.

## WAF and attack response

- Review blocked traffic in the WAF console → Web ACL → Overview and Sampled requests, or query the WAF log group.
- The alarm `<prefix>-waf-blocked-requests` fires at 500 blocked requests in 10 minutes. Confirm whether it is an attack or a false positive from a managed rule.
- To tune a rule, change `waf.tf` (scope-down or action override) and apply through Terraform. Do not edit the Web ACL in the console, or drift will be reverted.
- The rate limit is `waf_rate_limit` requests per IP in five minutes. Lower it temporarily during an incident via tfvars and apply.
- The `X-Origin-Verify` rule means an attacker cannot bypass CloudFront by resolving the ALB DNS name; keep `enable_origin_secret = true` outside controlled tests.

## CloudFront cache invalidation

Static assets are invalidated automatically when their content changes. To invalidate manually:

```bash
aws cloudfront create-invalidation \
  --distribution-id "$(terraform output -raw cloudfront_distribution_id)" \
  --paths "/static/*"
```

Dynamic responses use `CachingDisabled`, so no invalidation is needed for task data.

## Alarm response

| Alarm | First checks | Likely action |
| --- | --- | --- |
| `-alb-target-5xx` | App log group, RDS health, recent deploy | Roll back app version or inspect DB connectivity |
| `-alb-unhealthy-hosts` | Target group health, `/api/health` from a session | Check startup logs; ASG will replace the instance |
| `-alb-p95-latency` | Dashboard latency widget, RDS CPU/connections | Scale out or tune slow queries |
| `-asg-cpu-high` | ASG metrics and scaling activities | Confirm target tracking is adding capacity; raise max if at ceiling |
| `-rds-cpu-high`, `-rds-connections`, `-rds-free-storage` | RDS dashboard widgets | Scale the instance class, tune pool size, or raise storage limit |
| `-waf-blocked-requests` | WAF sampled requests | Attack triage or rule tuning |
| `-nat-port-errors` | NAT metrics, connection-heavy workload | Reduce egress, add NAT per AZ, or use more VPC endpoints |
| `-high-requests-per-target` | ASG activity | Expected during legitimate spikes; step scaling is already invoked |
| `-route53-health` (optional) | CloudFront and app health | Verify the public endpoint and DNS |

Every alarm sends its transition and OK state to the SNS topic. Confirm the email subscription during deployment or alerts are silently dropped.

## Routine teardown

Follow the destroy sequence in the [deployment guide](deployment-guide.md#8-destroy). Set `rds_deletion_protection = false` and `force_destroy_buckets = true` first if you intend a complete cleanup, and decide whether to keep the final snapshot.
