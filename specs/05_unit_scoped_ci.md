# Spec 05: Unit-Scoped CI

| Field | Value |
| :--- | :--- |
| **Status** | `Implemented` |
| **Owner** | Xavier Ruiz |
| **Component** | `.github/workflows` · GitHub Actions, OpenTofu + Terragrunt |
| **Archetype / Tier** | Infrastructure-as-Code & GitOps · Mini-Spec (`5 REQs`, `6 TCs`) |
| **Footprint (est.)** | ~5 files · ~260 changed lines (budget: ≤ 15 files, ≤ 800 lines) |
| **Depends On** | `01`, `02`, `03`, `04` |
| **Supersedes** | `04`, `02 §4.2` (single shared check and apply workflows) |

---

## 1. Overview & Design

### TL;DR
One shared pipeline made every change run both the platform and apps units, so an apps problem blocked platform changes and the reverse. This spec gives each unit its own PR check and apply workflow, triggered only by that unit's files. When both change in one merge, the apps apply runs after the platform apply.

### Architecture

```mermaid
%%{init: {"theme": "base", "themeCSS": "svg { background-color: #09090B !important; border-radius: 8px; }", "themeVariables": {"darkMode": true, "background": "#09090B", "mainBkg": "#18181B", "textColor": "#F4F4F5", "primaryColor": "#18181B", "primaryTextColor": "#F4F4F5", "primaryBorderColor": "#7C3AED", "lineColor": "#A855F7", "secondaryColor": "#16141F", "tertiaryColor": "#0F0F14", "edgeLabelBackground": "#18181B", "clusterBkg": "#0F0F14", "clusterBorder": "#52525B", "titleColor": "#D8B4FE", "fontFamily": "Inter, ui-sans-serif, system-ui, -apple-system, sans-serif", "fontSize": "13px"}, "flowchart": {"curve": "basis", "nodeSpacing": 42, "rankSpacing": 56, "padding": 14}}}%%
flowchart LR
    PF(["Platform files changed"]) ==>|"PR"| PC["Platform check\nstatic · plan"]
    AF(["apps/ or apps stack changed"]) ==>|"PR"| AC["Apps check\nstatic · plan"]
    PF ==>|"merge to main"| PA["Platform apply"]
    AF ==>|"merge to main"| AA["Apps apply"]
    PA ==>|"workflow_run on success"| AA
    PA ==>|"tofu apply"| PS[("uap/dev/platform state")]
    AA ==>|"tofu apply"| AS[("uap/dev/apps state")]

    classDef core fill:#2E1065,stroke:#A855F7,stroke-width:2px,color:#F5F3FF
    classDef store fill:#09090B,stroke:#C084FC,stroke-width:1.5px,color:#EDE9FE
    classDef external fill:#27272A,stroke:#71717A,stroke-width:1.5px,color:#E4E4E7
    class PC,AC,PA,AA core
    class PS,AS store
    class PF,AF external
```

### Key Design Decisions
- **Trigger by ownership:** Each unit's workflows watch only the files that unit owns, plus the shared Terragrunt root.
- **One lock queue:** Both apply workflows share a concurrency group, so applies never overlap.
- **Apps after platform:** The apps apply also fires when the platform apply succeeds, so a merge that changes both ends with apps applied last.

### Done Looks Like
- A manifest-only PR runs only the apps check, and a platform-only PR runs only the platform check (`TC-001`–`TC-006`).

---

## 2. Scope

### In Scope
- Replace the shared check and apply workflows with four unit-scoped ones.
- Path filters per unit, with the shared root triggering both.

### Out of Scope (Non-Goals)
- New identities, variables or environments.
- Tag promotion.

---

## 3. Functional Requirements

| ID | What | Why | How |
| :--- | :--- | :--- | :--- |
| `REQ-01` | Unit-scoped PR checks | A change runs only what it can affect | One check workflow per unit with its own path filter (§4.1) |
| `REQ-02` | Unit-scoped applies | Independent cadence and failures | One apply workflow per unit on push to `main` |
| `REQ-03` | Shared root triggers both | A root change affects every unit | Root file in both path filters |
| `REQ-04` | Apps follows platform | Apps needs platform outputs | Apps apply also runs after a successful platform apply |
| `REQ-05` | Serialized applies | No overlapping state writes | Both apply workflows use one concurrency group, never cancelled |

---

## 4. Contract & Blueprint

### 4.1 Workflows

| Workflow | Trigger | Paths it owns |
| :--- | :--- | :--- |
| `uap-platform-check` | Pull request | Platform stack, platform unit, shared root, its own file |
| `uap-apps-check` | Pull request | Apps stack, apps unit, `apps/`, shared root, its own file |
| `uap-platform-apply` | Push to `main` | Same paths as its check |
| `uap-apps-apply` | Push to `main`, platform apply success | Same paths as its check |

Identities, variables and fork-safety are unchanged from earlier specs.

---

## 5. Invariants & Failure Modes

### Key Invariants
- **Platform never waits on apps:** no platform workflow reads or depends on the apps unit.
- **Apply only from `main`,** enforced by the identity as before.

### Failure Modes

| Condition | Expected Behavior | Guarantee |
| :--- | :--- | :--- |
| Platform not yet applied | Apps plan or apply fails naming the missing outputs | Platform checks unaffected |
| Platform apply fails | Apps apply does not follow | No apps change applied |
| Both units merged together | Platform applies first, apps after | Serialized |

---

## 6. Acceptance & Verification (`TC-*`)

| Case | Scenario | Pass Condition |
| :--- | :--- | :--- |
| `TC-001` (`REQ-01`) | PR touching only `apps/` | Only the apps check runs |
| `TC-002` (`REQ-01`) | PR touching only the platform stack | Only the platform check runs |
| `TC-003` (`REQ-03`) | PR touching the shared root | Both checks run |
| `TC-004` (`REQ-02`) | Merge touching only `apps/` | Only the apps apply runs |
| `TC-005` (`REQ-04`) | Merge touching both units | Platform apply finishes before apps apply |
| `TC-006` (`REQ-05`) | Two applies queued | They run one after the other |
