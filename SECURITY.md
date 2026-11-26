# Security policy

## Supported versions

This is a reference project, not a maintained product. Security fixes are applied to the latest release only.

| Version | Supported |
| --- | --- |
| 1.0.x | Yes |

## Reporting a vulnerability

Do **not** open a public issue for a security problem. Email the repository maintainer through GitHub's private contact channel, or use GitHub's "Report a vulnerability" feature on the repository's Security tab. Include:

- affected file or resource
- steps to reproduce
- potential impact
- suggested fix, if you have one

You should receive an acknowledgement within a few days. Please allow time for a fix before disclosing publicly.

## Scope

In scope: the Terraform configuration, application code, bootstrap script, and documentation in this repository. Out of scope: the AWS account, local machine, or any deployment derived from these files — those are the operator's responsibility.

## Security notes for operators

- Deploy into a dedicated account or VPC and use a least-privilege deployment principal.
- Never commit `terraform.tfvars`, Terraform state, or generated credentials.
- Confirm the SNS email subscription so alarms are actually delivered.
- Keep `enable_origin_secret = true` and `alb_allow_public_access = false` outside controlled tests.
- Review the [security documentation](docs/security.md) and its known limitations before adapting this stack for real data.
