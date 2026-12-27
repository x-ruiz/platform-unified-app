# platform-unified-app

**UAP (Unified App Platform)**: a GCP platform for deploying software projects quickly, built on [`foundation-google-cloud`](https://github.com/x-ruiz/foundation-google-cloud) with OpenTofu and Terragrunt.

- Read [`OVERVIEW.md`](OVERVIEW.md) for purpose, goals, and the spec roadmap.
- Specs live in [`specs/`](specs/). Development follows spec-driven development (SDD).

Status: bootstrapping. No infrastructure yet.

## Features

- **Cloud Run hosting stack (Spec 01):** `infra/stacks/platform` creates a hardened project, a Docker Artifact Registry with cleanup, a private scale-to-zero smoke service, and a budget alert. Deployed per environment through Terragrunt in `infra/envs/<env>/platform` (`dev` only for now).

## Local checks

```bash
brew install opentofu terragrunt
./scripts/check_envs_layout.sh
(cd infra/stacks/platform && tofu init -backend=false && tofu fmt -check -recursive && tofu validate && tofu test)
```

## Changelog

- Spec 01: Cloud Run hosting stack (`dev`).
- Spec 02: GitHub Actions PR checks, read-only plan, apply on merge.
