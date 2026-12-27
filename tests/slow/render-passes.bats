# scripts/verify-render passes a clean tree, online and from its cache, end to end (slow tier).
# Apart from render-failures.bats so the two run in parallel.
# shellcheck source=helpers.bash
source "$BATS_TEST_DIRNAME/helpers.bash"

setup() {
  make_repo
}

@test "a clean tree passes" {
  run "$repo/scripts/verify-render" "$BATS_TEST_TMPDIR/out"
  [ "$status" -eq 0 ]
}

@test "with its cache filled, a render passes while GitHub is unreachable" {
  "$repo/scripts/verify-render" "$BATS_TEST_TMPDIR/out" >/dev/null 2>&1
  printf 'helm4_version=%s\nkustomize5_version=%s\n' "$(yq -p toml -oy .tools.helm "$repo/mise.toml")" "$(yq -p toml -oy .tools.kustomize "$repo/mise.toml")" >"$BATS_TEST_TMPDIR/tools"
  ARGO_TOOL_VERSIONS_FILE=$BATS_TEST_TMPDIR/tools RETRY_DELAY=0 HTTPS_PROXY=http://127.0.0.1:9 \
    run "$repo/scripts/verify-render" "$BATS_TEST_TMPDIR/out"
  [ "$status" -eq 0 ]
}
