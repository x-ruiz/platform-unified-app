# Overview: Unified App Platform (UAP)

High-level picture only. Contracts live in `specs/`.

## Purpose

A shared GCP platform for deploying software projects quickly: a project onboards with a small manifest and gets a place to run, a CI/CD path to it, and sane defaults for networking, identity, and secrets.

## Who It Is For

The repo owner's own software projects (`project-*` repos) that need somewhere to run. Public so the patterns can be reused; contains no project IDs, emails, or secrets.

## Goals

- Onboard a new app in minutes, not days.
- Keyless CI/CD (GitHub OIDC / WIF), no long-lived credentials.
- Tag-promoted environments (`dev` → `uat` → `prod`), matching `platform-unified-data`.
- Low idle cost.

## Deliverables

- OpenTofu modules and Terragrunt stacks for the hosting runtime and its supporting resources.
- An app onboarding manifest and the automation that consumes it.
- CI workflows for plan/apply and promotion.

## How It Fits Together

Built on `foundation-google-cloud` (organization, folders, state, keyless CI identity). Apps from `project-*` repos deploy onto this platform. Secrets integrate with the Unified Secrets Platform (USP) where applicable.

## Feature Areas and Spec Roadmap

| Spec | Feature | Status |
| :--- | :--- | :--- |
| 01 | Cloud Run hosting stack: `dev` project, registry, smoke service, budget | Implemented |
| 02 | GitHub Actions CI/CD: keyless plan on PR, apply on merge | Implemented |
| 03 | App onboarding: per-app runtime and deploy identities, opt-in public access | Implemented |
| 04 | Apps unit CI/CD: plan and apply for app onboarding | Superseded by 05 |
| 05 | Unit-scoped CI: separate check and apply workflows per unit | Implemented |
| 06 | Networking, domains, and TLS | Deferred (no spec until needed) |
| 07 | Observability baseline | Deferred (no spec until needed) |

Order and scope are provisional until each spec is drafted.

## Constraints and Non-Goals

- GCP only; depends on `foundation-google-cloud`.
- No application code lives here.
- Not a general-purpose Kubernetes platform.

## Tech Direction

OpenTofu + Terragrunt, GitHub Actions with WIF, Cloud Run as the default runtime (to be confirmed in spec 02). Pulumi is intentionally out of scope for this repo.

## Risks and Open Questions

- Cloud Run vs GKE for the default runtime.
- Shared vs per-app projects and the cost/isolation trade-off.
- Custom domain and load balancer cost for hobby workloads.
