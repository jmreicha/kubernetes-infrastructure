# scripts/bootstrap-cluster: install order and re-runs (docs/spec/bootstrap).
# shellcheck source=bootstrap_helpers.bash
source "$BATS_TEST_DIRNAME/bootstrap_helpers.bash"

@test "installs cilium, then seeds secrets and argo-cd, then applies the bootstrap layer" {
  run scripts/bootstrap-cluster "$work/clusters/baremetal.yaml"
  [ "$status" -eq 0 ]
  c=$(line_of 'helm upgrade --install cilium')
  a=$(line_of 'helm upgrade --install argo-cd')
  s=$(line_of 'op read')
  b=$(grep -n 'kubectl apply -f -' "$CALLS" | tail -1 | cut -d: -f1)
  [ -n "$c" ] && [ -n "$a" ] && [ "$c" -lt "$a" ] && [ "$s" -lt "$a" ] && [ "$a" -lt "$b" ]
  grep -q 'kind: AppProject' "$APPLIED"
  grep -q 'name: cluster' "$APPLIED"
  pin=$(yq '.catalog[] | select(.name == "cilium") | .version' cluster/values.yaml)
  grep -qF "helm upgrade --install cilium cilium --repo https://helm.cilium.io --version $pin" "$CALLS"
}

@test "no secret value ever appears in a command line or in output" {
  run scripts/bootstrap-cluster "$work/clusters/baremetal.yaml"
  [ "$status" -eq 0 ]
  refute grep -qE 'SECRET-VALUE|ARGO-TOKEN-VALUE|ADMIN-PW-VALUE' "$CALLS"
  refute grep -qE 'SECRET-VALUE|ARGO-TOKEN-VALUE|ADMIN-PW-VALUE' <<<"$output"
}

@test "existing secrets are left alone on a re-run" {
  STUB_EXISTING_SECRETS="op-credentials onepassword-token" \
    run scripts/bootstrap-cluster "$work/clusters/baremetal.yaml"
  [ "$status" -eq 0 ]
  refute grep -q '^op read' "$CALLS"
  refute grep -q 'exec' "$CALLS"
}

@test "installs cilium and argo-cd without their monitors, which Argo CD adds on adoption" {
  run scripts/bootstrap-cluster "$work/clusters/baremetal.yaml"
  [ "$status" -eq 0 ]
  [ -s "$CALLS.cilium.values" ] && [ -s "$CALLS.argo-cd.values" ]
  refute grep -qi 'servicemonitor' "$CALLS.cilium.values" "$CALLS.argo-cd.values"
}

@test "eks: removes the VPC CNI" {
  run scripts/bootstrap-cluster "$work/clusters/eks.yaml"
  [ "$status" -eq 0 ]
  grep -q 'kubectl -n kube-system delete daemonset aws-node' "$CALLS"
}

@test "talos: Cilium already installed by Talos is left for Argo CD to adopt" {
  STUB_CILIUM_PRESENT=1 run scripts/bootstrap-cluster "$work/clusters/baremetal.yaml"
  [ "$status" -eq 0 ]
  refute grep -q 'helm upgrade --install cilium' "$CALLS"
  grep -q 'helm upgrade --install argo-cd' "$CALLS"
  [[ "$output" == *"Cilium is already installed"* ]]
}

@test "a rerun leaves an Argo CD that already manages itself to Argo CD, and still re-applies the roots" {
  STUB_ARGO_ADOPTED=1 STUB_CILIUM_PRESENT=1 run scripts/bootstrap-cluster "$work/clusters/baremetal.yaml" --no-wait
  [ "$status" -eq 0 ]
  refute grep -q 'helm upgrade --install argo-cd' "$CALLS"
  [[ "$output" == *"Argo CD already manages itself"* ]]
  grep -q 'kind: AppProject' "$APPLIED"
}

@test "the Connect token is seeded without a trailing newline, which an HTTP Authorization header rejects" {
  STUB_OP_FILE_NEWLINE=1 run scripts/bootstrap-cluster "$work/clusters/baremetal.yaml" --no-wait
  [ "$status" -eq 0 ]
  [ "$(tail -c1 "$BATS_TEST_TMPDIR/seeded-onepassword-token-token" | od -An -c | tr -d ' ')" != '\n' ]
  [ -s "$BATS_TEST_TMPDIR/seeded-onepassword-token-token" ]
}

@test "every 1Password value is seeded without a trailing newline, whether a field or a file attachment" {
  STUB_OP_FILE_NEWLINE=1 run scripts/bootstrap-cluster "$work/clusters/baremetal.yaml" --no-wait
  [ "$status" -eq 0 ]
  for f in "$BATS_TEST_TMPDIR"/seeded-*; do
    [ -s "$f" ]
    [ "$(tail -c1 "$f" | od -An -c | tr -d ' ')" != '\n' ]
  done
  # A field gets no newline added either.
  [ -z "$(grep '^op read ' "$CALLS" | grep -v -- '--no-newline')" ]
}

# A client-side apply records what it set, and an older release's bootstrap would then remove what it doesn't know:
# the setting that keeps Argo CD from pruning the cluster root.
@test "the cluster root is applied as Argo CD, with no record for an older bootstrap to undo" {
  run scripts/bootstrap-cluster "$work/clusters/baremetal.yaml"
  [ "$status" -eq 0 ]
  a=$(grep -n 'kubectl apply -f - --server-side --force-conflicts --field-manager=argocd-controller' "$CALLS" | cut -d: -f1)
  s=$(line_of 'annotate application cluster kubectl.kubernetes.io/last-applied-configuration-')
  [ -n "$a" ] && [ -n "$s" ] && [ "$a" -lt "$s" ]
  # Argo CD's own mark, which applying as Argo CD without it would remove.
  yq -N '.metadata.annotations["argocd.argoproj.io/tracking-id"] // ""' "$APPLIED" >"$work/ids"
  grep -qx 'cluster:argoproj.io/Application:argocd/cluster' "$work/ids"
  grep -qx 'cluster:argoproj.io/AppProject:argocd/platform' "$work/ids"
}
