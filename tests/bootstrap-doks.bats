# scripts/bootstrap-cluster on DOKS and with argocd-agent (docs/spec/bootstrap, docs/spec/core Core.Doks).
# shellcheck source=bootstrap_helpers.bash
source "$BATS_TEST_DIRNAME/bootstrap_helpers.bash"

@test "doks: never installs or waits on Cilium, which DigitalOcean manages" {
  STUB_DEFAULT_SCS=do-block-storage run scripts/bootstrap-cluster "$work/clusters/doks.yaml"
  [ "$status" -eq 0 ]
  refute grep -q 'helm upgrade --install cilium' "$CALLS"
  refute grep -q 'application/cilium' "$CALLS"
  grep -q 'helm upgrade --install argo-cd' "$CALLS"
}

@test "doks: fails before installing anything unless do-block-storage is the only default" {
  STUB_DEFAULT_SCS="do-block-storage standard" run scripts/bootstrap-cluster "$work/clusters/doks.yaml"
  [ "$status" -ne 0 ]
  [[ "$output" == *do-block-storage* ]]
  refute grep -q '^helm upgrade' "$CALLS"
}
