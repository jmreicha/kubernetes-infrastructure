# scripts/check-argo-tools: mise.toml's Helm and Kustomize match the pinned Argo CD's (ADR 26).
setup() {
  cd "$BATS_TEST_DIRNAME/.." || exit
  helm=$(yq -p toml -oy '.tools.helm' mise.toml)
  kustomize=$(yq -p toml -oy '.tools.kustomize' mise.toml)
}

versions() { # helm kustomize -> a stand-in for Argo CD's hack/tool-versions.sh
  printf 'helm4_version=%s\nkustomize5_version=%s\n' "$1" "$2" >"$BATS_TEST_TMPDIR/versions"
  export ARGO_TOOL_VERSIONS_FILE="$BATS_TEST_TMPDIR/versions"
}

@test "matching versions pass" {
  versions "$helm" "$kustomize"
  run scripts/check-argo-tools
  [ "$status" -eq 0 ]
}

@test "a different version fails, naming the tool and both versions" {
  versions 0.0.1 "$kustomize"
  run scripts/check-argo-tools
  [ "$status" -ne 0 ]
  [[ "$output" == *"helm $helm"*0.0.1* ]]
  versions "$helm" 0.0.2
  run scripts/check-argo-tools
  [ "$status" -ne 0 ]
  [[ "$output" == *"kustomize $kustomize"*0.0.2* ]]
}

@test "a version missing from Argo CD's list fails instead of passing" {
  versions "" "$kustomize"
  run scripts/check-argo-tools
  [ "$status" -ne 0 ]
  [[ "$output" == *"no known version"* ]]
}

@test "the names newer Argo CD releases use are read too" {
  printf 'HELM_VERSION=%s\nKUSTOMIZE_VERSION=%s\n' "$helm" "$kustomize" >"$BATS_TEST_TMPDIR/versions"
  export ARGO_TOOL_VERSIONS_FILE="$BATS_TEST_TMPDIR/versions"
  run scripts/check-argo-tools
  [ "$status" -eq 0 ]
  printf 'HELM_VERSION=0.0.1\nKUSTOMIZE_VERSION=%s\n' "$kustomize" >"$BATS_TEST_TMPDIR/versions"
  run scripts/check-argo-tools
  [ "$status" -ne 0 ]
  [[ "$output" == *"helm $helm"*0.0.1* ]]
}
