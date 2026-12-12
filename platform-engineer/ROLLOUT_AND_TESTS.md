# Rollout and test plan

## What the local plan proves / does not prove
- **Proves:** input schema, allowlist guard, energy receives the feature, market's
  planned configuration is identical to the baseline, a non-approved domain is rejected.
- **Does NOT prove:** DNS resolution, routing/NSG/firewall, source-side approval,
  credentials, Unity Catalog permissions, job behaviour. `terraform_data` is a mock.

## Local evidence
Run from `platform-engineer/domain-feature-starter`:
- `./scripts/check-feature.sh` -> `ALL CHECKS PASSED`
  1. market keeps exactly 5 keys (no `external_ingestion`).
  2. energy has `external_ingestion` with `target_catalog = energy_dev`.
  3. market trying to enable the feature fails with "not approved for domain 'market'".
- Plan of market before vs after the change: `planned_values` identical (`diff` empty).

## 1. Git / CI (what I would do in the real repository)
1. Work on a branch and open a PR with the `terraform plan` output of energy and market attached.
2. CI (required status checks): `terraform fmt -check`, `validate` on both domain roots,
   and `scripts/check-feature.sh`.
3. Review: CODEOWNERS (see DESIGN.md) requires platform approval for the module and
   allowlist, plus security approval for domain roots.
4. PR: enable it in energy dev. Apply to **energy dev** first; no test/prod until validated.
5. Branch protection: required reviews, required status checks, no direct pushes to main.

## 2. Validation in Databricks dev
**Network**
- FQDN resolves to a *private* IP from the cluster (`nslookup`).
- Port reachable from the cluster (`nc -zv host port`); no public path to the source is used.
- Failure signals: timeout (routing/NSG/firewall), public IP returned (private DNS zone not linked),
  TLS/certificate errors, endpoint stuck in "Pending" approval.

**Access**
- Connection/secret usable by `grp-energy-data`, NOT by a principal from another domain.
- Credential is read-only, kept in Key Vault, never in code or logs.
- Failure signals: permission denied, auth errors after secret rotation.

**Data (synthetic sample `data/readings.csv`)**
| Case | What I would test | Rule to confirm with the source owner |
|---|---|---|
| `e-41` duplicated | Exact duplicate removed in silver, kept in bronze; re-running the job adds no rows | What is the unique key: `record_id` or `(record_id, event_time_utc)`? Is a new `updated_at_utc` for the same id a correction? |
| `e-42` null value | Row kept, value stays null (not imputed to 0), counted in a null-rate metric | Does null mean "not measured", "pending" or "error"? Is it filled in later? |
| `e-43` event 09:55, updated 10:12 | Accepted as late arrival (17 min lag). Flag the opposite case (`event_time_utc > updated_at_utc`) | Timezone/clock of the source, expected max latency, are late updates backfilled? |
| Zero / negative values | NOT rejected; only profiled and reported | Are they valid for this metric? Which unit? |

Other tests: idempotent re-run (MERGE on key), watermark with a small overlap window to catch late data,
source schema change, empty batch.

**Failure signals / alerts:** job failures, row-count drift vs source,
duplicates in silver > 0, connection latency or timeouts.

## 3. Disable / rollback
1. Pause the Databricks job (stops load on the source immediately).
2. Set `external_ingestion = null` in `domains/energy/main.tf` (or revert the PR); the plan shows
   removal of endpoint/connection/grants; apply in dev.
3. Revoke/rotate the DB credential; ask the source owner to remove the private endpoint approval.
4. Data already in bronze/silver is kept, or dropped with the data owner's approval.
5. Market is unaffected throughout: its plan has no diff.

Rollback is low risk because the whole feature sits behind one optional input.