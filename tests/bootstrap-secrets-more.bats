# scripts/bootstrap-cluster: more secret seeding; see bootstrap-secrets.bats.
# shellcheck source=bootstrap_helpers.bash
source "$BATS_TEST_DIRNAME/bootstrap_helpers.bash"

@test "seeds arc's GitHub App Secret in arc-runners when arc is enabled" {
  STUB_DEFAULT_SCS=do-block-storage run scripts/bootstrap-cluster "$work/clusters/doks.yaml"
  [ "$status" -eq 0 ]
  grep -q 'kubectl create secret generic arc-github-app -n arc-runners --from-file=github_app_id=.* --from-file=github_app_installation_id=.* --from-file=github_app_private_key=' "$CALLS"
}

@test "seeds the tailscale OAuth client without trailing newlines, which the operator doesn't trim" {
  run scripts/bootstrap-cluster "$work/clusters/baremetal.yaml"
  [ "$status" -eq 0 ]
  grep -q '^op read --no-newline op://infra/lab-tailscale/client-id$' "$CALLS"
  grep -q '^op read --no-newline op://infra/lab-tailscale/client-secret$' "$CALLS"
  grep -q 'kubectl create secret generic operator-oauth -n tailscale --from-file=client_id=.* --from-file=client_secret=' "$CALLS"
}

@test "seeds openbao's seal key without a trailing newline, which OpenBao doesn't trim" {
  run scripts/bootstrap-cluster "$work/clusters/eks.yaml"
  [ "$status" -eq 0 ]
  grep -q '^op read --no-newline op://infra/eks-openbao/seal-key$' "$CALLS"
  grep -q 'kubectl create secret generic openbao-seal -n openbao --from-file=key=' "$CALLS"
}

@test "seeds velero's repository password without a trailing newline, and its credentials file" {
  run scripts/bootstrap-cluster "$work/clusters/baremetal.yaml"
  [ "$status" -eq 0 ]
  grep -q '^op read --no-newline op://infra/lab-velero/repo-password$' "$CALLS"
  grep -q 'kubectl create secret generic velero-repo-credentials -n velero --from-file=repository-password=' "$CALLS"
  grep -q 'kubectl create secret generic velero-credentials -n velero --from-file=cloud=' "$CALLS"
}

@test "skips velero's credentials file when it signs in with Pod Identity" {
  run scripts/bootstrap-cluster "$work/clusters/eks.yaml"
  [ "$status" -eq 0 ]
  grep -q 'generic velero-repo-credentials -n velero' "$CALLS"
  refute grep -q 'generic velero-credentials' "$CALLS"
}
