# Diagram placement guide

Use this guide when annotating a redrawn TaskBoard diagram. It uses only the services already present in the reference architecture: users, CloudFront, S3, an internet-facing ALB, AWS WAF, EC2 in an Auto Scaling group, NAT gateways, an internet gateway, RDS, Secrets Manager, Systems Manager, CloudWatch, SNS and VPC networking. No extra service is required.

If your redraw uses different icon art, place each label by its **role** rather than by its picture.

## Table of contents

- [1. Subnets, route tables and NAT gateways](#1-subnets-route-tables-and-nat-gateways)
- [2. Auto Scaling policies](#2-auto-scaling-policies)
- [3. AWS WAF](#3-aws-waf)
- [4. Systems Manager Session Manager](#4-systems-manager-session-manager)
- [5. Exact edits to your redrawn diagram](#5-exact-edits-to-your-redrawn-diagram)
- [Quick overlay checklist](#quick-overlay-checklist)

## 1. Subnets, route tables and NAT gateways

Draw the VPC as three tiers in each of two Availability Zones. Each tier gets its own route table; the route table is a **label at the subnet boundary**, not a resource icon.

| Tier | Where to draw it | What to put inside it | Route table label |
| --- | --- | --- | --- |
| Public | Top tier, adjacent to the internet gateway | ALB nodes and NAT gateways. Each NAT gateway has an Elastic IP and sits in a public subnet. | `0.0.0.0/0 → Internet Gateway` |
| Private app | Middle tier | EC2 instances managed by the Auto Scaling group. No public IPs. | `0.0.0.0/0 → NAT gateway in the same AZ` (or `→ NAT-A` for both AZs if you deliberately use one NAT gateway) |
| Private data | Bottom tier | RDS primary and Multi-AZ standby. No public endpoint. | `local routes only — no 0.0.0.0/0` |

Additional markers:

- Draw the **internet gateway on the VPC edge**, with an arrow from the public route table to it.
- Draw **one NAT gateway per AZ** in the public tier. With the default `single_nat_gateway = false`, AZ A's private app route table points to NAT-A and AZ B's points to NAT-B.
- Draw an arrow from the private app tier to **S3** labelled `gateway endpoint`; attach that endpoint to the private app route tables only.
- Draw a coarse NACL boundary around each tier, but keep the security-group arrows as the primary traffic path.

Do **not** put NAT gateways in the private subnets, and do **not** give the database subnets a default route. Those are the two most common diagram mistakes.

## 2. Auto Scaling policies

Draw a dashed boundary labelled **EC2 Auto Scaling group** around the two TaskBoard EC2 instances in the private app subnets. Label it `min 2 · desired 2 · max 6` and draw the ALB target-group arrow into it.

Then add two small policy notes inside the ASG boundary or immediately beside it, with dashed arrows from the CloudWatch area:

| Policy note | Where to draw it | Label |
| --- | --- | --- |
| Target tracking | Inside or beside the ASG box | `CPU target tracking · 55% · 180s warm-up` |
| Step scaling | Beside the ASG box, with a dashed arrow from CloudWatch | `RequestCountPerTarget > 800 → Alarm → Step scaling +1 / +2` |

The CloudWatch alarm is the trigger for the step policy, so draw the arrow **CloudWatch alarm → ASG**, not ALB → ASG for scaling. The ALB arrow into the ASG is the traffic path; the CloudWatch arrow is the control path.

## 3. AWS WAF

Place WAF **on the regional ALB**, not on CloudFront and not on the EC2 instances. The clearest placement is a small shield/badge directly above or overlapping the ALB icon in the public subnet, immediately after the CloudFront → ALB arrow.

Label it:

`Regional WAFv2 Web ACL · associated with ALB · managed rules + rate limit`

Also draw a thin arrow from the WAF badge to **CloudWatch Logs** labelled `WAF logs`. Static `/static/*` requests are served by S3 through OAC and do not traverse the regional WAF; CloudFront response-header policies cover that path.

## 4. Systems Manager Session Manager

Session Manager is an **operator access path**, not a data-path service. Draw it like this:

```text
Operator / IAM user
        │
        ▼
AWS Systems Manager → Session Manager
        │
        ▼
TaskBoard EC2 instances (private app subnets)
```

Placement details:

- Put the operator icon outside the VPC, or in the shared-services band at the bottom of the diagram.
- Put the **Systems Manager** icon in the shared-services band and draw a dashed arrow from it up to the EC2 instances in the private app subnets.
- Label the arrow `Bastion-free shell via SSM Agent · no SSH · no port 22`.
- Add a small note on the private app subnet: `Outbound HTTPS 443 via NAT → SSM endpoints`.
- Do not draw a bastion host, key pair, or inbound internet rule to the instances. The instance role with `AmazonSSMManagedInstanceCore` is what permits the session.

This is the access path used instead of SSH. It works because the instances can reach the Systems Manager service over HTTPS through the NAT gateways (or through VPC interface endpoints if you add them later).

## 5. Exact edits to your redrawn diagram

The export `Untitled Diagram.drawio.html` was reviewed. An annotated copy with all of the edits below already applied is available as [`user-architecture-annotated.html`](diagrams/user-architecture-annotated.html) and [`user-architecture-annotated.png`](diagrams/user-architecture-annotated.png). The icon art already uses the correct subnet groups, but several **text labels and connector placements** need correcting.

### Subnets and routing

| Current position in your diagram | Change |
| --- | --- |
| Top-left and top-right boxes at y≈286 | Keep these as **Public Subnet**. They correctly contain the ALB and NAT gateway icons. Add the label `Route table: 0.0.0.0/0 → Internet Gateway`. |
| Middle-left and middle-right boxes at y≈378 (currently text says `Public Subnet`) | Rename to **Private App Subnet**. They contain the two EC2 instances and the Auto Scaling group icon. Add `Route table: 0.0.0.0/0 → NAT Gateway in the same AZ`. |
| Bottom-left and bottom-right boxes at y≈468 (currently text says `Public Subnet`) | Rename to **Private Data Subnet**. They contain RDS primary and standby. Add `No default route — local routes only`. |
| NAT gateway icons at y≈311 | Keep them in the public subnets. Add a small `EIP` tag to each NAT gateway. |
| Internet Gateway at y≈192 | Keep it at the top of the VPC and draw the public route-table arrow to it. |

### Auto Scaling and WAF

- Your `AutoScailing Group` icon sits between the two middle private subnets. Replace it with a **dashed box that spans both private app subnets** around the two EC2 instances, labelled `Auto Scaling group · min 2 / desired 2 / max 6`.
- The WAF icon currently sits beside CloudFront at the top. Move it down and attach it to the **Application Load Balancer** in the public subnet, labelled `Regional WAFv2 Web ACL on ALB`. The Terraform code does **not** configure CloudFront WAF.
- Add a dashed arrow from **Amazon CloudWatch** (right side, y≈236) to the ASG box labelled `CPU target tracking 55%` and `RequestCountPerTarget > 800 → step scaling +1/+2`.
- Add a thin arrow from WAF to the **CloudWatch Logs** icon at the bottom labelled `WAF logs`.

### Session Manager and cleanup

- The **AWS Systems Manager** icon is at the bottom-left (x≈123, y≈803). Draw a dashed arrow from it up to **both EC2 instances** in the private app subnets, labelled `Session Manager · bastion-free · no SSH / port 22`.
- Add a note on the private app subnets: `Outbound HTTPS 443 via NAT → SSM endpoints`.
- The second **Route 53** icon at the bottom (x≈214, y≈944) is a duplicate. Remove it, or label it `Route 53 health check (optional)` if you meant to show the optional DNS health check.
- Add small security-group notes: `ALB SG: CloudFront prefix list + X-Origin-Verify` beside the ALB, and `RDS SG: 3306 from app SG only` beside the database boxes.

## Quick overlay checklist

- [ ] Six subnets: public / private app / private data in two AZs.
- [ ] Public route table points to the internet gateway.
- [ ] Each private app route table points to a NAT gateway in the public tier.
- [ ] Database route table has no internet route.
- [ ] S3 gateway endpoint attached to the private app route tables.
- [ ] ASG boundary around EC2 in private app subnets, with min/desired/max label.
- [ ] CPU target-tracking note beside the ASG.
- [ ] `RequestCountPerTarget` alarm arrow from CloudWatch to the step-scaling policy on the ASG.
- [ ] WAF badge attached to the ALB, with a logs arrow to CloudWatch Logs.
- [ ] Systems Manager arrow from operator → SSM → EC2, labelled bastion-free / no SSH.
