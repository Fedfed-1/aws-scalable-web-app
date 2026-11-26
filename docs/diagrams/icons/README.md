# Architecture icon assets

The diagram uses the **official AWS Architecture Icons** rather than hand-drawn glyphs. This directory contains the subset of SVG files used by [`../architecture.html`](../architecture.html).

| File | AWS icon |
| --- | --- |
| `amazon-cloud.svg` | AWS Cloud (architecture group icon) |
| `amazon-vpc.svg` | Amazon VPC (resource icon) |
| `public-subnet.svg` | Public subnet (architecture group icon) |
| `private-subnet.svg` | Private subnet (architecture group icon) |
| `aws-users.svg` | Users (general resource icon) |
| `amazon-route53.svg` | Amazon Route 53 |
| `amazon-cloudfront.svg` | Amazon CloudFront |
| `amazon-s3.svg` | Amazon Simple Storage Service |
| `amazon-vpc-internet-gateway.svg` | Amazon VPC Internet Gateway |
| `elastic-load-balancing-alb.svg` | Elastic Load Balancing Application Load Balancer |
| `aws-waf.svg` | AWS WAF |
| `amazon-vpc-nat-gateway.svg` | Amazon VPC NAT Gateway |
| `amazon-ec2.svg` | Amazon EC2 |
| `amazon-ec2-auto-scaling.svg` | Amazon EC2 Auto Scaling |
| `amazon-rds.svg` | Amazon RDS |
| `aws-systems-manager.svg` | AWS Systems Manager |
| `amazon-cloudwatch.svg` | Amazon CloudWatch |
| `amazon-sns.svg` | Amazon SNS |
| `aws-secrets-manager.svg` | AWS Secrets Manager |
| `aws-cloudformation.svg` | AWS CloudFormation (represents infrastructure as code) |
| `aws-shield.svg` | Shield (general resource icon, represents defence in depth) |

**Source package:** [AWS Architecture Icons](https://aws.amazon.com/architecture/icons/), `Icon-package_07312026.zip`, downloaded 2026-11-26 from the AWS Architecture Icons page. The SVGs are copied unmodified so the rendered diagram uses AWS's official artwork. Refer to the AWS site for current icon usage terms.

To render the PNG after changing the HTML or icons:

```bash
cd /path/to/taskboard-tools
NODE_PATH=/path/to/node_modules node shot.js
```

The screenshot script loads `architecture.html` at 2400 × 1500 CSS pixels with a device scale factor of 2 and writes `../architecture.png`.
