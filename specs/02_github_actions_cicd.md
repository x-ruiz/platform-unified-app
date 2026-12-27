# Spec 02: GitHub Actions CI/CD for the Platform Stack

| Field | Value |
| :--- | :--- |
| **Status** | `Implemented` |
| **Owner** | Xavier Ruiz |
| **Component** | `.github/workflows` · GitHub Actions, OpenTofu + Terragrunt |
| **Archetype / Tier** | Infrastructure-as-Code & GitOps · Mini-Spec (`6 REQs`, `7 TCs`) |
| **Footprint (est.)** | ~4 files · ~220 changed lines (budget: ≤ 15 files, ≤ 800 lines) |
| **Depends On** | `01` |

---

## 1. Overview & Design

### TL;DR
Spec 01 is applied by hand. This spec adds keyless GitHub Actions so every pull request gets static checks and a read-only plan, and every merge to `main` applies the `dev` platform unit. Credentials come from the foundation's workload identity and variables, so no secret is stored in the repo.

### Architecture

```mermaid
%%{init: {"theme": "base", "themeCSS": "svg { background-color: #09090B !important; border-radius: 8px; }", "themeVariables": {"darkMode": true, "background": "#09090B", "mainBkg": "#18181B", "textColor": "#F4F4F5", "primaryColor": "#18181B", "primaryTextColor": "#F4F4F5", "primaryBorderColor": "#7C3AED", "lineColor": "#A855F7", "secondaryColor": "#16141F", "tertiaryColor": "#0F0F14", "edgeLabelBackground": "#18181B", "clusterBkg": "#0F0F14", "clusterBorder": "#52525B", "titleColor": "#D8B4FE", "fontFamily": "Inter, ui-sans-serif, system-ui, -apple-system, sans-serif", "fontSize": "13px"}, "flowchart": {"curve": "basis", "nodeSpacing": 42, "rankSpacing": 56, "padding": 14}}}%%
flowchart LR
    PR(["Pull request"]) ==>|"opened or updated"| Chk["PR check\nfmt · validate · scan · tests"]
    Chk ==>|"OIDC token"| Plan["Plan job\nplan SA · read-only"]
    Plan -.->|"plan output"| PR
    Merge(["Merge to main"]) ==>|"push event"| Apply["Apply job\napply SA · main only"]
    Apply ==>|"tofu apply"| Dev[("dev platform unit")]

    classDef core fill:#2E1065,stroke:#A855F7,stroke-width:2px,color:#F5F3FF
    classDef store fill:#09090B,stroke:#C084FC,stroke-width:1.5px,color:#EDE9FE
    classDef external fill:#27272A,stroke:#71717A,stroke-width:1.5px,color:#E4E4E7
    class Chk,Plan,Apply core
    class Dev store
    class PR,Merge external
```

### Key Design Decisions
- **Two identities, two jobs:** Plan can only read and runs on PRs; apply can mutate but only from `main`.
- **Path-filtered:** Workflows run only when infra or workflow files change, so doc edits cost nothing.
- **Serialized applies:** One concurrency group per environment prevents overlapping state writes.

### Done Looks Like
- A PR touching `infra/` shows a passing check and a plan; merging it applies automatically (`TC-001`–`TC-007`).

---

## 2. Scope

### In Scope
- A PR check workflow and an apply workflow for the `dev` platform unit.
- Static checks and offline mocked tests as required PR checks.
- Consumption of the foundation-provided repository variables.

### Out of Scope (Non-Goals)
- Tag-based promotion and `uat` or `prod` pipelines.
- App deploy pipelines (owned by app repos).
- Cost estimation and drift detection.

---

## 3. Functional Requirements

| ID | What | Why | How |
| :--- | :--- | :--- | :--- |
| `REQ-01` | Static checks on every infra PR | Catch errors before plan | Format, validate, lint, security scan, mocked tests |
| `REQ-02` | Read-only plan on PRs | Reviewers see the change | Plan identity runs with locking disabled, output posted to the PR |
| `REQ-03` | Apply on merge to `main` | Main always reflects reality | Apply identity, `main` ref only |
| `REQ-04` | Keyless auth | No stored credentials | OIDC token exchanged via the foundation provider (§4.1) |
| `REQ-05` | Serialized applies | Avoid state races | Concurrency group per environment, no cancel on apply |
| `REQ-06` | Fork safety | Untrusted code gets no cloud access | Cloud jobs skipped for fork PRs |

---

## 4. Contract & Blueprint

### 4.1 Repository Variables (set by the foundation)

| Variable | Meaning | Used By |
| :--- | :--- | :--- |
| `UAP_GCP_WIF_PROVIDER` | Workload identity provider path | Both jobs |
| `UAP_GCP_PLAN_SA` | Read-only identity email | Plan job |
| `UAP_GCP_APPLY_SA` | Mutating identity email | Apply job |
| `UAP_GCP_STATE_BUCKET` | Remote state bucket | Terragrunt root |
| `UAP_GCP_STATE_KMS_KEY_ID` | State encryption key | Terragrunt root |
| `UAP_GCP_PLATFORM_FOLDER_ID` | Parent folder for projects | Stack input |
| `UAP_GCP_BILLING_ACCOUNT_ID` | Billing account | Stack input |

### 4.2 Workflows

| Workflow | Trigger | Identity |
| :--- | :--- | :--- |
| `uap-pr-check` | Pull request touching `infra/**` or workflows | Plan SA |
| `uap-apply` | Push to `main` touching `infra/**` | Apply SA |

---

## 5. Invariants & Failure Modes

### Key Invariants
- **No long-lived credentials** exist in the repo or its secrets for GCP access.
- **Plan never mutates:** the plan identity holds read-only roles only.
- **Apply runs only from `main`:** enforced by the identity's branch condition, not just the workflow.

### Failure Modes

| Condition | Expected Behavior | Guarantee |
| :--- | :--- | :--- |
| Static check fails | PR check fails, no plan runs | No cloud access used |
| Variable missing or empty | Job fails fast with the variable name | No partial run |
| Apply fails mid-run | Job fails, next merge retries | State lock released |

---

## 6. Acceptance & Verification (`TC-*`)

| Case | Scenario | Pass Condition |
| :--- | :--- | :--- |
| `TC-001` (`REQ-01`) | PR with a badly formatted file | Check fails on format |
| `TC-002` (`REQ-02`) | PR changing `infra/` | Plan job runs with the plan identity and shows output |
| `TC-003` (`REQ-02`) | PR job attempts a mutation | Denied by IAM |
| `TC-004` (`REQ-03`) | Merge to `main` | Apply job runs and succeeds |
| `TC-005` (`REQ-04`) | Search repo secrets and workflows | No GCP key or JSON credential present |
| `TC-006` (`REQ-05`) | Two merges in quick succession | Applies run one after the other |
| `TC-007` (`REQ-06`) | PR from a fork | Cloud jobs are skipped |
