# scripts/retry-download: only an overloaded or unreachable server is worth another try.
setup() {
  cd "$BATS_TEST_DIRNAME/.." || exit
  export RETRY_DELAY=0 COUNT=$BATS_TEST_TMPDIR/count
  # Fails with $1 until the attempt number reaches $2.
  cat >"$BATS_TEST_TMPDIR/cmd" <<'S'
#!/usr/bin/env bash
echo x >>"$COUNT"
[ "$(wc -l <"$COUNT")" -ge "$2" ] && { echo done; exit 0; }
echo "$1" >&2
exit 3
S
  chmod +x "$BATS_TEST_TMPDIR/cmd"
}

@test "server and network errors from helm, git, and kubeconform are retried until they clear" {
  for msg in 'failed to fetch https://x/c.tgz : 503 Backend.max_conn reached' \
    'fatal: unable to access: The requested URL returned error: 502' \
    'failed downloading schema at https://x: GET https://x giving up after 3 attempt(s)' \
    'dial tcp 1.2.3.4:443: i/o timeout' \
    'GET "https://public.ecr.aws/v2/karpenter/karpenter/manifests/1.15.0": response status code 429: toomanyrequests: Data limit exceeded' \
    'GET "https://ghcr.io/v2/x/manifests/1.0.0": response status code 503: Service Unavailable'; do
    rm -f "$COUNT"
    run scripts/retry-download "$BATS_TEST_TMPDIR/cmd" "$msg" 3
    [ "$status" -eq 0 ]
    [[ "$output" == *done ]]
    [ "$(wc -l <"$COUNT")" -eq 3 ]
  done
}

@test "a real failure isn't retried, and keeps its output and exit code" {
  for msg in 'chart "reloader" version "99.9.9" not found' 'x.yaml - Service a is invalid: port 503 is not allowed' 'failed to fetch https://x/c.tgz : 404 Not Found'; do
    rm -f "$COUNT"
    run scripts/retry-download "$BATS_TEST_TMPDIR/cmd" "$msg" 9
    [ "$status" -eq 3 ]
    [[ "$output" == *"$msg"* ]]
    [ "$(wc -l <"$COUNT")" -eq 1 ]
  done
}

@test "it gives up on a server that stays down" {
  run scripts/retry-download "$BATS_TEST_TMPDIR/cmd" 'c.tgz : 503 Service Unavailable' 99
  [ "$status" -eq 3 ]
  [ "$(wc -l <"$COUNT")" -eq 4 ]
}

@test "a git source that can't be fetched fails the render and leaves nothing in the cache" {
  sed 's#url=$(jq -r .spec.source.repoURL.*#url=file:///nonexistent#' scripts/render >"$BATS_TEST_TMPDIR/render"
  mkdir -p "$BATS_TEST_TMPDIR/repo/scripts" "$BATS_TEST_TMPDIR/repo/tests"
  cp -R cluster examples mise.toml "$BATS_TEST_TMPDIR/repo/"
  cp tests/tool-versions.env "$BATS_TEST_TMPDIR/repo/tests/"
  cp scripts/retry-download "$BATS_TEST_TMPDIR/repo/scripts/"
  install -m 755 "$BATS_TEST_TMPDIR/render" "$BATS_TEST_TMPDIR/repo/scripts/render"
  # Only the git-sourced entries, so no chart is downloaded.
  yq -i '.catalog |= map(select(.path))' "$BATS_TEST_TMPDIR/repo/cluster/values.yaml"
  yq -i 'del(.components.cilium) | .externalCni = true' "$BATS_TEST_TMPDIR/repo/examples/baremetal-minimal.yaml"
  run "$BATS_TEST_TMPDIR/repo/scripts/render" "$BATS_TEST_TMPDIR/repo/examples/baremetal-minimal.yaml" "$BATS_TEST_TMPDIR/out"
  [ "$status" -ne 0 ]
  [[ "$output" == *"cannot fetch"* ]]
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/repo/.cache/git" 2>/dev/null)" ]
}
