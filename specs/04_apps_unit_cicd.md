# Spec 04: Apps Unit CI/CD

| Field | Value |
| :--- | :--- |
| **Status** | `Draft (Pending Approval)` |
| **Owner** | Xavier Ruiz |
| **Component** | `.github/workflows` · GitHub Actions, OpenTofu + Terragrunt |
| **Archetype / Tier** | Infrastructure-as-Code & GitOps · Mini-Spec (`4 REQs`, `5 TCs`) |
| **Footprint (est.)** | ~3 files · ~80 changed lines (budget: ≤ 15 files, ≤ 800 lines) |
| **Depends On** | `01`, `02`, `03` |
| **Supersedes** | `02` scope (CI covers the platform unit only) |

---

## 1. Overview & Design

### TL;DR
Onboarding an app means adding `apps/<name>.yaml`, but the apps unit from spec 03 is only tested in CI, never planned or applied. This spec extends the existing PR and apply workflows so the apps unit gets a read-only plan on PRs and is applied on merge, always after the platform unit.

### Architecture

```mermaid
%%{init: {"theme": "base", "themeCSS": "svg { background-color: #09090B !important; border-radius: 8px; }", "themeVariables": {"darkMode": true, "background": "#09090B", "mainBkg": "#18181B", "textColor": "#F4F4F5", "primaryColor": "#18181B", "primaryTextColor": "#F4F4F5", "primaryBorderColor": "#7C3AED", "lineColor": "#A855F7", "secondaryColor": "#16141F", "tertiaryColor": "#0F0F14", "edgeLabelBackground": "#18181B", "clusterBkg": "#0F0F14", "clusterBorder": "#52525B", "titleColor": "#D8B4FE", "fontFamily": "Inter, ui-sans-serif, system-ui, -apple-system, sans-serif", "fontSize": "13px"}, "flowchart": {"curve": "basis", "nodeSpacing": 42, "rankSpacing": 56, "padding": 14}}}%%
flowchart LR
    PR(["PR touching infra or apps/"]) ==>|"plan SA"| P1["Plan platform"]
    P1 ==>|"then"| P2["Plan apps"]
    Merge(["Merge to main"]) ==>|"apply SA"| A1["Apply platform"]
    A1 ==>|"then"| A2["Apply apps"]
    A2 ==>|"identities"| Apps[("App deploy and runtime SAs")]

    classDef core fill:#2E1065,stroke:#A855F7,stroke-width:2px,color:#F5F3FF
    classDef store fill:#09090B,stroke:#C084FC,stroke-width:1.5px,color:#EDE9FE
    classDef external fill:#27272A,stroke:#71717A,stroke-width:1.5px,color:#E4E4E7
    class P1,P2,A1,A2 core
    class Apps store
    class PR,Merge external
```

### Key Design Decisions
- **Same identities, same gates:** The existing plan and apply identities and the fork-safety rule are reused unchanged.
- **Platform before apps:** The apps unit reads the platform unit's outputs, so it always runs second.
- **Manifest changes trigger CI:** Edits under `apps/` count as infra changes.

### Done Looks Like
- A PR adding an app manifest shows both plans; merging applies platform then apps (`TC-001`–`TC-005`).

---

## 2. Scope

### In Scope
- Plan and apply steps for the apps unit in the existing workflows.
- `apps/**` added to the workflow path filters.

### Out of Scope (Non-Goals)
- New identities, new variables, `uat` or `prod`.
- Tag promotion.

---

## 3. Functional Requirements

| ID | What | Why | How |
| :--- | :--- | :--- | :--- |
| `REQ-01` | Plan the apps unit on PRs | Reviewers see identity changes | Plan identity, after the platform plan, output posted to the PR |
| `REQ-02` | Apply the apps unit on merge | Onboarding needs no manual step | Apply identity, after the platform apply |
| `REQ-03` | Manifest edits trigger CI | New apps are picked up | Path filters include `apps/**` |
| `REQ-04` | Ordered, serialized runs | The apps unit needs platform outputs | One job per environment, platform step first, shared concurrency group |

---

## 4. Contract & Blueprint

### 4.1 Workflow Changes

| Workflow | Change | Identity |
| :--- | :--- | :--- |
| `uap-pr-check` | Add apps unit plan after the platform plan; add `apps/**` filter | Plan SA |
| `uap-apply` | Add apps unit apply after the platform apply; add `apps/**` filter | Apply SA |

No new repository variables are introduced.

---

## 5. Invariants & Failure Modes

### Key Invariants
- **Apps never run before platform** in the same run.
- **Plan stays read-only;** apply runs only from `main`.

### Failure Modes

| Condition | Expected Behavior | Guarantee |
| :--- | :--- | :--- |
| Platform step fails | Apps step does not run | No apps change applied |
| Invalid manifest | Plan fails with the field name | No apply attempted |

---

## 6. Acceptance & Verification (`TC-*`)

| Case | Scenario | Pass Condition |
| :--- | :--- | :--- |
| `TC-001` (`REQ-01`) | PR changing `apps/` | Platform and apps plans both appear on the PR |
| `TC-002` (`REQ-02`) | Merge adding a manifest | Apps unit applied, identities exist |
| `TC-003` (`REQ-03`) | PR touching only `apps/**` | Workflows trigger |
| `TC-004` (`REQ-04`) | Platform plan fails | Apps plan is skipped |
| `TC-005` (`REQ-01`) | Invalid manifest | Plan fails naming the field |
