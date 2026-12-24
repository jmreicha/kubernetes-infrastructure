# scripts/bootstrap-cluster: secret seeding (docs/spec/bootstrap SecretSeed).
# In two files because scripts/bats-tests runs files in parallel.
# shellcheck source=bootstrap_helpers.bash
source "$BATS_TEST_DIRNAME/bootstrap_helpers.bash"

@test "seeds every secret the cluster needs" {
  run scripts/bootstrap-cluster "$work/clusters/baremetal.yaml"
  [ "$status" -eq 0 ]
  for s in op-credentials onepassword-token kargo-admin cloudflare-api-token kubechecks-tokens keycloak democratic-csi-driver-config grafana velero-repo-credentials velero-credentials; do
    grep -q "name: $s" "$APPLIED" || {
      echo "missing $s"
      return 1
    }
  done
}

@test "seeds each enabled identity add-on's secret and no others" {
  run scripts/bootstrap-cluster "$work/clusters/eks.yaml"
  [ "$status" -eq 0 ]
  secrets=$(yq 'select(.kind == "Secret") | .metadata.name' "$APPLIED")
  grep -qx authentik <<<"$secrets"
  grep -qx oauth2-proxy <<<"$secrets"
  refute grep -q keycloak <<<"$secrets"
}

@test "seeds grafana's admin Secret in monitoring when grafana is enabled" {
  run scripts/bootstrap-cluster "$work/clusters/eks.yaml"
  [ "$status" -eq 0 ]
  grep -q 'kubectl create secret generic grafana -n monitoring --from-file=admin-user=.* --from-file=admin-password=' "$CALLS"
}

@test "skips grafana's admin Secret when grafana is not enabled" {
  STUB_DEFAULT_SCS=do-block-storage run scripts/bootstrap-cluster "$work/clusters/doks.yaml"
  [ "$status" -eq 0 ]
  refute grep -q 'name: grafana' "$APPLIED"
}
