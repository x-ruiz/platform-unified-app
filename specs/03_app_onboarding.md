# Spec 03: App Onboarding Manifest

| Field | Value |
| :--- | :--- |
| **Status** | `Implemented` |
| **Owner** | Xavier Ruiz |
| **Component** | `infra/stacks/apps`, `infra/envs/dev/apps`, `apps/` manifests · OpenTofu + Terragrunt |
| **Archetype / Tier** | Infrastructure-as-Code · Mini-Spec (`8 REQs`, `9 TCs`) |
| **Footprint (est.)** | ~11 files · ~480 changed lines (budget: ≤ 15 files, ≤ 800 lines) |
| **Depends On** | `01`, `02` |
| **Supersedes** | `01 §5` private-by-default invariant, for apps with `public: true` only |

---

## 1. Overview & Design

### TL;DR
A new software project should reach Cloud Run by adding one small YAML file. This spec adds an `apps` stack that reads those manifests and, per app, creates a runtime identity, a keyless deploy identity bound to the app's GitHub repository, and registry push rights. The app's own CI then builds, pushes, and deploys; the platform never needs to change for a new release.

### Architecture

```mermaid
%%{init: {"theme": "base", "themeCSS": "svg { background-color: #09090B !important; border-radius: 8px; }", "themeVariables": {"darkMode": true, "background": "#09090B", "mainBkg": "#18181B", "textColor": "#F4F4F5", "primaryColor": "#18181B", "primaryTextColor": "#F4F4F5", "primaryBorderColor": "#7C3AED", "lineColor": "#A855F7", "secondaryColor": "#16141F", "tertiaryColor": "#0F0F14", "edgeLabelBackground": "#18181B", "clusterBkg": "#0F0F14", "clusterBorder": "#52525B", "titleColor": "#D8B4FE", "fontFamily": "Inter, ui-sans-serif, system-ui, -apple-system, sans-serif", "fontSize": "13px"}, "flowchart": {"curve": "basis", "nodeSpacing": 42, "rankSpacing": 56, "padding": 14}}}%%
flowchart LR
    M(["apps/name.yaml"]) ==>|"manifest"| Stack["apps stack"]
    Stack ==>|"per app"| RT["Runtime SA\nno roles"]
    Stack ==>|"per app"| DP["Deploy SA\nkeyless · repo-bound"]
    DP ==>|"push images"| Reg[("Artifact Registry apps")]
    DP ==>|"deploy revision"| Svc["Cloud Run service\nowned by the app"]
    Svc -.->|"runs as"| RT
    Repo(["App repo CI"]) ==>|"OIDC token"| DP

    classDef core fill:#2E1065,stroke:#A855F7,stroke-width:2px,color:#F5F3FF
    classDef store fill:#09090B,stroke:#C084FC,stroke-width:1.5px,color:#EDE9FE
    classDef external fill:#27272A,stroke:#71717A,stroke-width:1.5px,color:#E4E4E7
    class Stack,RT,DP,Svc core
    class Reg store
    class M,Repo external
```

### Key Design Decisions
- **Platform grants, app deploys:** The platform owns identities and permissions; the app owns its service, image, and release cadence.
- **Scoped deploy rights:** A deploy identity can act only on services named for its app and may impersonate only its own runtime identity.
- **Public is a flag, not a default:** `public: true` is the only way an app becomes reachable without authentication.
- **Separate stack:** Apps change often while the project rarely does, so they apply independently.

### Done Looks Like
- Mocked tests pass offline (`TC-001`–`TC-009`).
- An app repo using its deploy identity can push an image and deploy `<app>` but nothing else.

---

## 2. Scope

### In Scope
- Manifest schema and validation.
- Per-app runtime and deploy service accounts.
- Keyless trust from the app's GitHub repository to its deploy identity.
- Optional unauthenticated access for one app's service.
- Outputs the app CI needs.

### Out of Scope (Non-Goals)
- Creating the Cloud Run service itself, environment variables, secrets, scaling settings.
- Custom domains and load balancers.
- `uat` and `prod` onboarding.

---

## 3. Functional Requirements

| ID | What | Why | How |
| :--- | :--- | :--- | :--- |
| `REQ-01` | One manifest per app | Onboarding is a single file | `apps/<name>.yaml` validated against the schema in §4.1 |
| `REQ-02` | Runtime identity per app | Least privilege at runtime | Dedicated service account with no project roles |
| `REQ-03` | Keyless deploy identity | No stored credentials | Service account trusting only the manifest's repository via workload identity |
| `REQ-04` | Registry push rights | Apps publish images | Writer role on the shared registry only |
| `REQ-05` | Scoped deploy rights | One app cannot touch another | Deploy role limited to services prefixed with the app name; may act as its runtime identity only |
| `REQ-06` | Opt-in public access | Web apps need it, others must not have it | `public: true` grants invoker to everyone for that app's services only |
| `REQ-07` | Validation before apply | Fail early | Name, repository and flag checks per §4.1 |
| `REQ-08` | Outputs for app CI | Apps need coordinates | Per-app outputs per §4.2 |

---

## 4. Contract & Blueprint

### 4.1 Manifest Fields

| Field | Type | Constraint |
| :--- | :--- | :--- |
| `name` | `string` | 3–20 chars, lowercase letters, digits, hyphens; unique |
| `github_repository` | `string` | `owner/name`, owned by `x-ruiz` |
| `public` | `bool` | Optional, default `false` |

Example manifest:

```yaml
name: gre-compass
github_repository: x-ruiz/project-gre-compass
public: false
```

### 4.2 Outputs (per app)

| Output | Value | Consumer |
| :--- | :--- | :--- |
| `deploy_sa_email` | Deploy identity email | App CI |
| `runtime_sa_email` | Runtime identity email | App CI |
| `wif_provider` | Workload identity provider path | App CI |
| `registry_url` | Registry path from Spec 01 | App CI |

### 4.3 IAM / Security Bindings

| Principal | Scope & Role | Purpose |
| :--- | :--- | :--- |
| Deploy SA | Registry: writer | Push images |
| Deploy SA | Project: run developer, limited to services named `<name>*` | Deploy revisions |
| Deploy SA | Runtime SA: service account user | Attach runtime identity |
| Runtime SA | None | Least privilege |
| `allUsers` | Invoker on `<name>*` services, only when `public: true` | Public web apps |

---

## 5. Invariants & Failure Modes

### Key Invariants
- **Repo-bound trust:** Only the manifest's repository can obtain a token for that app's deploy identity.
- **No cross-app reach:** A deploy identity cannot deploy, or act as the runtime identity of, another app.
- **No keys:** No service account keys are created.

### Failure Modes

| Condition | Expected Behavior | Guarantee |
| :--- | :--- | :--- |
| Invalid name, repository, or flag | Plan fails with the file and field | Nothing created |
| Duplicate app name | Plan fails | Nothing created |
| Public access blocked by org policy | Apply fails on that binding only | Other apps unaffected |

---

## 6. Acceptance & Verification (`TC-*`)

| Case | Scenario | Pass Condition |
| :--- | :--- | :--- |
| `TC-001` (`REQ-01`) | Checked-in example manifest | Planned with both service accounts |
| `TC-002` (`REQ-02`) | Plan | Runtime SA has no project roles |
| `TC-003` (`REQ-03`) | Plan | Trust condition matches only the manifest repository |
| `TC-004` (`REQ-04`) | Plan | Deploy SA has registry writer, nothing broader |
| `TC-005` (`REQ-05`) | Two apps | Each deploy SA is limited to its own name prefix and runtime SA |
| `TC-006` (`REQ-06`) | `public: false` | No `allUsers` binding planned |
| `TC-007` (`REQ-06`) | `public: true` | `allUsers` invoker planned for that app only |
| `TC-008` (`REQ-07`) | Repository `bad` | Plan fails validation |
| `TC-009` (`REQ-08`) | Plan | All outputs in §4.2 exist per app |
