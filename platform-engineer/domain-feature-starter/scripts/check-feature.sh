#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RES='module.domain.terraform_data.domain_configuration'
SEL=".planned_values.root_module.child_modules[].resources[] | select(.address==\"$RES\") | .values.input"

plan_input() { # $1 = root dir
  local dir="$1" out
  [ -d "$dir" ] || { echo "ERROR: directory not found: $dir" >&2; exit 1; }
  terraform -chdir="$dir" init -backend=false -input=false >/dev/null
  terraform -chdir="$dir" plan -input=false -out=tfplan >/dev/null
  out=$(terraform -chdir="$dir" show -json tfplan | jq "$SEL")
  rm -f "$dir/tfplan"
  if [ -z "$out" ] || [ "$out" = "null" ]; then
    echo "ERROR: empty plan input for $dir" >&2; exit 1
  fi
  echo "$out"
}

echo "1) market keeps its original configuration (no external_ingestion)"
MARKET=$(plan_input "$ROOT/domains/market")
echo "$MARKET"
echo "$MARKET" | jq -e 'keys == ["catalog_name","data_classification","domain","environment","owner_group"]' >/dev/null
echo "   OK"

echo "2) energy has the feature enabled"
ENERGY=$(plan_input "$ROOT/domains/energy")
echo "$ENERGY"
echo "$ENERGY" | jq -e '.external_ingestion.target_catalog == "energy_dev"' >/dev/null
echo "   OK"

echo "3) negative test: market trying to enable the feature must FAIL"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/main.tf" <<EOF
module "domain" {
  source              = "$ROOT/modules/domain"
  domain              = "market"
  environment         = "dev"
  catalog_name        = "market_dev"
  data_classification = "internal"
  owner_group         = "grp-market-data"
  external_ingestion = {
    source_name           = "x"
    private_endpoint_name = "pe-x"
    approval_ref          = "none"
  }
}
EOF
terraform -chdir="$TMP" init -backend=false -input=false >/dev/null
if OUT=$(terraform -chdir="$TMP" plan -input=false 2>&1); then
  echo "   FAIL: plan succeeded but should have been rejected"; exit 1
fi
if echo "$OUT" | grep -q "not approved for domain 'market'"; then
  echo "   OK (rejected by guard)"
else
  echo "   FAIL: plan failed, but not because of the guard:"; echo "$OUT"; exit 1
fi
echo "ALL CHECKS PASSED"