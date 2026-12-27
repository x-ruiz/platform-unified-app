# Spec 01: Cloud Run Hosting Stack

| Field | Value |
| :--- | :--- |
| **Status** | `Implemented` |
| **Owner** | Xavier Ruiz |
| **Component** | `infra/stacks/platform`, `infra/envs/dev/platform` · OpenTofu + Terragrunt |
| **Archetype / Tier** | Infrastructure-as-Code · Full Spec (`8 REQs`, `8 TCs`) |
| **Footprint (est.)** | ~12 files · ~450 changed lines (budget: ≤ 15 files, ≤ 800 lines) |
| **Depends On** | — (external: `foundation-google-cloud` `unified-app-platform` folder and CI identity) |

---

## 1. Overview & Design

### TL;DR
There is nowhere to run containerized apps yet. This spec builds the shared `dev` environment for them: one hardened GCP project in the platform folder with Cloud Run enabled, a private Docker registry with automatic cleanup, a cost budget, and a smoke-test service that proves the runtime works. Later specs add CI and per-app onboarding on top.

### Architecture

```mermaid
%%{init: {"theme": "base", "themeCSS": "svg { background-color: #09090B !important; border-radius: 8px; }", "themeVariables": {"darkMode": true, "background": "#09090B", "mainBkg": "#18181B", "textColor": "#F4F4F5", "primaryColor": "#18181B", "primaryTextColor": "#F4F4F5", "primaryBorderColor": "#7C3AED", "lineColor": "#A855F7", "secondaryColor": "#16141F", "tertiaryColor": "#0F0F14", "edgeLabelBackground": "#18181B", "clusterBkg": "#0F0F14", "clusterBorder": "#52525B", "titleColor": "#D8B4FE", "fontFamily": "Inter, ui-sans-serif, system-ui, -apple-system, sans-serif", "fontSize": "13px"}, "flowchart": {"curve": "basis", "nodeSpacing": 42, "rankSpacing": 56, "padding": 14}}}%%
flowchart TB
    Fnd(["Foundation\nunified-app-platform folder · state · billing"])

    subgraph Envs["1. infra/envs/dev (Terragrunt, no .tf files)"]
        Root["root.hcl\nbackend · encryption · provider"]
        Unit["platform unit"]
    end

    subgraph Stack["2. infra/stacks/platform"]
        Proj["Project\nAPIs · labels · no default network"]
        Reg[("Artifact Registry\napps · cleanup policies")]
        Smoke["Cloud Run smoke service\nprivate · scale to zero"]
        Bud["Budget alert"]
    end

    Fnd ==>|"state bucket · KMS key"| Root
    Root ==>|"generated config"| Unit
    Unit ==>|"tofu apply"| Proj
    Proj ==>|"creates"| Reg
    Proj ==>|"deploys"| Smoke
    Proj ==>|"attaches"| Bud
    Reg -.->|"docker push"| Apps(["Future app repos"])

    classDef core fill:#2E1065,stroke:#A855F7,stroke-width:2px,color:#F5F3FF
    classDef store fill:#09090B,stroke:#C084FC,stroke-width:1.5px,color:#EDE9FE
    classDef external fill:#27272A,stroke:#71717A,stroke-width:1.5px,color:#E4E4E7
    class Proj,Smoke core
    class Reg store
    class Fnd,Apps external
```

### Key Design Decisions
- **Cloud Run first:** Scale-to-zero containers cost almost nothing idle and need no cluster to run.
- **Apps own their deploys:** The platform supplies the project and registry; each app's CI will push an image and deploy its own service, so the platform repo never changes per app.
- **Private by default:** No service is publicly invokable in this spec; public access is an explicit opt-in owned by app onboarding.
- **`dev` only, layout ready for more:** Terragrunt `envs/<env>` allows `uat` and `prod` to be added without restructuring.

### Done Looks Like
- `tofu fmt -check`, `tofu validate`, `trivy`, and the mocked tests pass offline (`TC-001`–`TC-008`).
- After a manual apply, an authenticated request to the smoke service returns HTTP 200.

---

## 2. Scope

### In Scope
- Terragrunt root and `dev` platform unit, with encrypted remote state from the foundation.
- A hardened project in the platform folder with the needed APIs.
- A Docker Artifact Registry repository with cleanup policies.
- An optional private Cloud Run smoke-test service.
- A billing budget with alert emails.

### Out of Scope (Non-Goals)
- CI workflows, plan/apply automation, tag promotion.
- Per-app registration, runtime service accounts, deploy identities, public access.
- Custom domains, load balancers, VPC connectors, secrets.
- `uat` and `prod` environments.

---

## 3. Functional Requirements

### Environment & Project

| ID | What | Why | How |
| :--- | :--- | :--- | :--- |
| `REQ-01` | Shared Terragrunt root | One place for backend, encryption, provider | `root.hcl` generates all three; no `.tf` files under `infra/envs` |
| `REQ-02` | Hardened `dev` project | Safe default baseline | Created in the platform folder, no default network, deletion protected, mandatory labels |
| `REQ-03` | Enable required APIs | Runtime and registry work on first apply | One service enablement per API in §4.2 |

### Runtime & Registry

| ID | What | Why | How |
| :--- | :--- | :--- | :--- |
| `REQ-04` | Docker registry `apps` | One place for all app images | Artifact Registry repo in the platform region |
| `REQ-05` | Registry cleanup | Storage cost stays bounded | Keep the latest N versions, delete untagged after N days (§4.3) |
| `REQ-06` | Smoke-test service | Proves Cloud Run works end to end | Sample hello image, private, min instances 0, dedicated service account with no roles |

### Cost & Hygiene

| ID | What | Why | How |
| :--- | :--- | :--- | :--- |
| `REQ-07` | Budget alert | A runaway service is noticed early | Billing budget on the project with 50/90/100% thresholds to configured emails |
| `REQ-08` | Validated inputs | Fail before any mutation | Variable validation per §4.3 |

---

## 4. Contract & Blueprint

### 4.1 Directory Layout

```text
infra/
├── envs/
│   ├── root.hcl
│   └── dev/platform/        # Terragrunt unit
└── stacks/platform/         # OpenTofu stack, tests/, module-versions.yaml
```

### 4.2 Resource Blueprint

| Resource | Key Settings | Notes |
| :--- | :--- | :--- |
| Project | In platform folder, no default network | Id gets a random suffix |
| Enabled APIs | `run`, `artifactregistry`, `iam`, `iamcredentials`, `cloudresourcemanager`, `serviceusage`, `billingbudgets`, `monitoring` | `*.googleapis.com` |
| Artifact Registry `apps` | Docker format, region from input | Cleanup per §4.3 |
| Smoke service `hello` | Private, 1 vCPU / 512Mi, max 1 instance | Created only when enabled |
| Budget | 50% / 90% / 100% of `budget_amount` | Emails from input |

Mandatory labels on every labelable resource:

| Label | Value |
| :--- | :--- |
| `platform` | `unified-app` |
| `env` | `dev` |
| `managed_by` | `opentofu` |

### 4.3 Stack Inputs

| Input | Type | Default | Constraint |
| :--- | :--- | :--- | :--- |
| `env` | `string` | *required* | One of `dev`, `uat`, `prod` |
| `folder_id` | `string` | *required* | Numeric folder id |
| `billing_account_id` | `string` | *required* | `XXXXXX-XXXXXX-XXXXXX` |
| `region` | `string` | `us-central1` | Valid Cloud Run region |
| `registry_keep_count` | `number` | `10` | 1–100 |
| `registry_untagged_days` | `number` | `7` | 1–90 |
| `budget_amount` | `number` | `20` | Whole USD, > 0 |
| `budget_alert_emails` | `list(string)` | `[]` | Valid emails |
| `smoke_service_enabled` | `bool` | `true` | — |

### 4.4 Stack Outputs

| Output | Format / Value | Consumer |
| :--- | :--- | :--- |
| `project_id` | Generated project id | App onboarding spec |
| `region` | Region string | App CI |
| `registry_url` | `<region>-docker.pkg.dev/<project>/apps` | App CI |
| `smoke_service_url` | `https://…run.app`, or `null` when disabled | Operators |

### 4.5 IAM / Security Bindings

| Principal | Scope & Role | Purpose |
| :--- | :--- | :--- |
| Smoke runtime SA | None | Least privilege for the sample service |
| `allUsers` | Never granted | No public access in this spec |

---

## 5. Invariants & Failure Modes

### Key Invariants
- **Private by default:** No `allUsers` or `allAuthenticatedUsers` binding exists anywhere in the stack.
- **No idle cost beyond storage:** Services scale to zero and registry versions are bounded.
- **No static keys:** The stack creates no service account keys.

### Failure Modes

| Condition | Expected Behavior | Guarantee |
| :--- | :--- | :--- |
| Invalid `env`, billing id, or retention value | Plan fails with a validation message | Nothing created |
| Folder missing or not accessible | Apply fails at project creation | No partial resources |
| API not yet enabled | Apply orders API enablement before dependents | No manual retry |

---

## 6. Acceptance & Verification (`TC-*`)

| Case | Scenario | Pass Condition |
| :--- | :--- | :--- |
| `TC-001` (`REQ-01`) | Inspect `infra/envs` | `root.hcl` present, zero `.tf` files |
| `TC-002` (`REQ-02`) | Mocked plan | Project in the folder, no default network, deletion protected, labels set |
| `TC-003` (`REQ-03`) | Mocked plan | Every API in §4.2 is enabled |
| `TC-004` (`REQ-04`, `REQ-05`) | Mocked plan | Docker repo `apps` with both cleanup policies at defaults |
| `TC-005` (`REQ-06`) | Mocked plan, default inputs | Smoke service planned, no invoker binding, max 1 instance |
| `TC-006` (`REQ-06`) | `smoke_service_enabled = false` | No service planned; `smoke_service_url` is `null` |
| `TC-007` (`REQ-07`) | Mocked plan | Budget with three thresholds and the given emails |
| `TC-008` (`REQ-08`) | `env = "staging"` | Plan fails validation, zero resources |
