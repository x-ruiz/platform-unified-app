# AGENTS.md

- Follow SDD: every change traces to a spec in `specs/NN_*.md`. Implemented specs are frozen.
- Read `OVERVIEW.md` before planning or writing a spec.
- Stack: OpenTofu + Terragrunt on GCP. Run `tofu fmt -check -recursive` and `terragrunt validate` (once stacks exist) before committing.
- Never commit secrets, project IDs, or personal details; this repo is public.
- Branch before changing anything; never commit to `main`.
