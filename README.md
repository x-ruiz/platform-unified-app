# platform-unified-app

**UAP (Unified App Platform)**: a GCP platform for deploying software projects quickly, built on [`foundation-google-cloud`](https://github.com/x-ruiz/foundation-google-cloud) with OpenTofu and Terragrunt.

- Read [`OVERVIEW.md`](OVERVIEW.md) for purpose, goals, and the spec roadmap.
- Specs live in [`specs/`](specs/). Development follows spec-driven development (SDD).

Status: bootstrapping. No infrastructure yet.

## Features

- **Cloud Run hosting stack (Spec 01):** `infra/stacks/platform` creates a hardened project, a Docker Artifact Registry with cleanup, a private scale-to-zero smoke service, and a budget alert. Deployed per environment through Terragrunt in `infra/envs/<env>/platform` (`dev` only for now).

- **App onboarding (Spec 03):** add `apps/<name>.yaml` and `infra/stacks/apps` creates the app's runtime service account, a keyless repo-bound deploy service account, registry push rights, and optional public access. The app's own CI builds, pushes, and deploys.

## Local checks

```bash
brew install opentofu terragrunt
./scripts/check_envs_layout.sh
for s in platform apps; do (cd infra/stacks/$s && tofu init -backend=false && tofu fmt -check -recursive && tofu validate && tofu test); done
```

## Changelog

- Spec 01: Cloud Run hosting stack (`dev`).
- Spec 02: GitHub Actions PR checks, read-only plan, apply on merge.
- Spec 03: app onboarding manifest and per-app identities.
- Spec 04: CI plans and applies the apps unit after the platform unit.
- Spec 05: separate check and apply workflows per unit (platform, apps).
