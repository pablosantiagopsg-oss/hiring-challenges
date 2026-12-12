# Design:

## Boundaries
- **modules/domain (shared, platform team):** it would own the optional `external_ingestion`
  input, the allowlist guard and (in a real module) private endpoint + Unity Catalog connection.
- **domains/energy:** it sets `external_ingestion` as optional.
- **domains/market:** untouched. Default is `null`, so its plan is identical to before.

## Data path (Databricks job over JDBC through a private endpoint)

```mermaid
flowchart LR
  subgraph EXT["External"]
    DB[("External DB")]
  end
  subgraph AZ["Azure - private network"]
    PE["Private Endpoint + Private DNS"]
    KV["Key Vault: read-only DB credential"]
  end
  subgraph DBX["Databricks dev workspace (VNet injected)"]
    CONN["UC connection / secret scope<br/>granted only to grp-energy-data"]
    JOB["Ingestion job<br/>incremental by updated_at_utc"]
    subgraph CAT["Catalog energy_dev"]
      B["bronze: raw, append-only"]
      S["silver: deduplicated + validated"]
      Q["quarantine: rejected rows"]
    end
  end
  DB -- "Private Link" --> PE --> JOB
  KV --> CONN --> JOB
  JOB --> B --> S
  JOB -.-> Q
```

## Module and domain boundaries

```mermaid
flowchart TB
  M["modules/domain<br/>variable external_ingestion = null (default)<br/>allowlist: [energy]<br/>precondition"]
  E["domains/energy<br/>external_ingestion = { ... }"]
  K["domains/market<br/>(no change)"]
  E --> M
  K --> M
  M -- "energy: feature rendered" --> OE["plan: includes external_ingestion"]
  M -- "market: key absent" --> OK["plan: identical to baseline"]
```

## How the feature stays limited to energy

**1. Technical guard (implemented and tested here).**
`precondition` + `external_ingestion_allowed_domains = ["energy"]` in the module.
`terraform plan` fails for any other domain. `scripts/check-feature.sh` proves it
with a negative test (market tries to enable it and is rejected by the guard).

**2. Human guard: code review with CODEOWNERS (described, not configured).**
The technical guard lives in code, so someone could edit the allowlist. In the real
platform repository I would add a `CODEOWNERS` file so that changes to the module,
the allowlist and `domains/*/main.tf` need approval from the owning teams, plus
GitHub branch protection (mandatory PR, "require review from Code Owners",
required status checks, no direct pushes to main).

**3. Automatic guard: CI (described; the check script is included).**
On every pull request the pipeline would run: `terraform fmt -check`,
`init -backend=false` (In production environments it would use a remote state) + `validate` on every domain root, and `scripts/check-feature.sh`
(market unchanged by exact key set + energy has the feature + market enabling it is
rejected). It is a required status check, so a PR cannot be merged if it fails.

**4. Controls outside Terraform (not demonstrable locally).**
Unity Catalog grants only to `grp-energy-data`; the private endpoint approval on the
source side is per domain; Azure Policy/RBAC restricts who can create private
endpoints and in which resource groups.

## Key assumptions
- The source is reachable through Private Link (or a private IP routable from our VNet).
- The dev workspace is VNet-injected and has a route plus private DNS to the endpoint.
- The source has a stable `record_id` and a reliable `updated_at_utc`.
- The guard is only as strong as the review process around the allowlist.
