# Contributing

Contributions are welcome. This repository is a teaching reference, so clarity and correctness matter more than cleverness.

## Ground rules

- Keep the architecture understandable end to end. Avoid adding modules or abstractions that hide the AWS resources being demonstrated.
- Do not commit credentials, account IDs, public IP addresses, or generated state files.
- Any new AWS resource must have a Terraform definition, tags from `local.common_tags`, and documentation in `docs/architecture.md`.
- Prefer variables with defaults over hardcoded values when the change affects cost or availability.

## Development workflow

```bash
git clone <your-fork-url>
cd taskboard-aws

# Application
cd source/app
npm ci
npm test

# Infrastructure
cd ../terraform
terraform fmt -recursive
terraform init -backend=false
terraform validate
```

Run `./scripts/validate.sh` from the repository root to run all offline checks at once. Commit only when everything passes.

## Changing the application

- Add or update tests in `source/app/test/app.test.js` for behavior changes.
- Keep secrets out of source and user data; read them from Parameter Store or Secrets Manager.
- Keep inline CSS/JS out of the HTML view — the CSP forbids it. Static assets belong in `source/static`.
- If static files change, no diagram update is needed, but confirm the CloudFront invalidation logic still targets the right path.

## Changing the diagram

Edit `docs/diagrams/architecture.html` and re-render the PNG at 1800×1100 CSS pixels with a device scale factor of 2. Keep the editable source in the repository and embed the PNG in the README. Follow the AWS Solutions architecture-diagram style: white canvas, pastel draw.io-style group boxes, compact icon-and-label services, and numbered arrows. Service icons must come from the official AWS Architecture Icons package; copy the needed SVG into `docs/diagrams/icons/` and record the source in `docs/diagrams/icons/README.md`. Do not replace official icons with hand-drawn glyphs.

## Changing documentation

- Update the README links if you add or rename a document.
- Keep cost figures approximate and label them as estimates.
- Describe trade-offs, not just benefits, in `design-decisions.md`.

## Pull requests

- Use a descriptive title and explain what the change demonstrates.
- Include the commands you ran and their results.
- Do not include `terraform.tfvars`, `.terraform/`, state files, `node_modules/`, or generated ZIPs.
- CI must pass before review. `terraform apply` is never run in CI.
