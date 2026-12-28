# scripts/bootstrap-cluster: cluster values kept in another repo, and references that name the vault as ${OP_VAULT}.
# shellcheck source=bootstrap_helpers.bash
source "$BATS_TEST_DIRNAME/bootstrap_helpers.bash"

# A minimal bare-metal cluster whose values file lives in another repo, read with a token.
live() {
  mkdir -p "$work/lab"
  yq '.clusterName = "lab"
    | .valuesRepo = {"url": "https://github.com/example/infra-live.git", "revision": "main", "path": "kubernetes/lab/values.yaml"}
    | .secretRefs.onepasswordCredentials = "op://${OP_VAULT}/lab-connect/credentials"
    | .secretRefs.valuesRepoToken = "op://${OP_VAULT}/infra-live-argocd/token"' \
    examples/baremetal-minimal.yaml >"$work/lab/values.yaml"
}

@test "the cluster root reads its values from the other repo" {
  live
  OP_VAULT=Pinchy run scripts/bootstrap-cluster "$work/lab/values.yaml" --no-wait
  [ "$status" -eq 0 ]
  root=$(yq 'select(.kind == "Application" and .metadata.name == "cluster")' "$APPLIED")
  [ "$(yq '.spec.sources[0].helm.valueFiles[0]' <<<"$root")" = '$values/kubernetes/lab/values.yaml' ]
  [ "$(yq '.spec.sources[1].repoURL' <<<"$root")" = https://github.com/example/infra-live.git ]
}

@test "seeds Argo CD's credentials for the values repo, as a repository Secret" {
  live
  OP_VAULT=Pinchy run scripts/bootstrap-cluster "$work/lab/values.yaml" --no-wait
  [ "$status" -eq 0 ]
  grep -q '^op read --no-newline op://Pinchy/infra-live-argocd/token$' "$CALLS"
  grep -q 'kubectl create secret generic values-repo -n argocd --from-file=url=.* --from-file=username=.* --from-file=password=' "$CALLS"
  [ "$(yq 'select(.metadata.name == "values-repo") | .metadata.labels["argocd.argoproj.io/secret-type"]' "$APPLIED")" = repository ]
}

@test "references name their vault through OP_VAULT" {
  live
  OP_VAULT=Pinchy run scripts/bootstrap-cluster "$work/lab/values.yaml" --no-wait
  [ "$status" -eq 0 ]
  grep -q '^op read --no-newline op://Pinchy/lab-connect/credentials$' "$CALLS"
  refute grep -q 'OP_VAULT' "$CALLS"
}

@test "an unset OP_VAULT fails before touching the cluster" {
  live
  unset OP_VAULT
  run scripts/bootstrap-cluster "$work/lab/values.yaml" --no-wait
  [ "$status" -ne 0 ]
  [[ "$output" == *OP_VAULT* ]]
  refute grep -q '^kubectl' "$CALLS"
}

@test "a values file in a folder must sit in the folder named for the cluster" {
  live
  mkdir -p "$work/other"
  mv "$work/lab/values.yaml" "$work/other/values.yaml"
  OP_VAULT=Pinchy run scripts/bootstrap-cluster "$work/other/values.yaml" --no-wait
  [ "$status" -ne 0 ]
  [[ "$output" == *lab* && "$output" == *other* ]]
}

@test "a values file named platform.yaml takes its cluster name from its folder" {
  live
  mv "$work/lab/values.yaml" "$work/lab/platform.yaml"
  yq -i '.valuesRepo.path = "kubernetes/lab/platform.yaml"' "$work/lab/platform.yaml"
  OP_VAULT=Pinchy run scripts/bootstrap-cluster "$work/lab/platform.yaml" --no-wait
  [ "$status" -eq 0 ]
  root=$(yq 'select(.kind == "Application" and .metadata.name == "cluster")' "$APPLIED")
  [ "$(yq '.spec.sources[0].helm.valueFiles[0]' <<<"$root")" = '$values/kubernetes/lab/platform.yaml' ]
}

@test "a cluster file named platform.yaml without valuesRepo keeps its own name" {
  mkdir -p "$work/clusters"
  yq '.clusterName = "platform"' examples/baremetal-minimal.yaml >"$work/clusters/platform.yaml"
  run scripts/bootstrap-cluster "$work/clusters/platform.yaml" --no-wait
  [ "$status" -eq 0 ]
}
