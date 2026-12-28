# scripts/check-chart-apps: a chart update that carries a breaking app update needs a person (ADR 88).
setup() {
  repo=$BATS_TEST_TMPDIR/repo
  mkdir -p "$repo/scripts" "$repo/cluster" "$BATS_TEST_TMPDIR/bin"
  cp "$BATS_TEST_DIRNAME/../scripts/check-chart-apps" "$BATS_TEST_DIRNAME/../scripts/retry-download" "$repo/scripts/"
  # Stands in for the registry: the chart version is "<chart>-<app>", so each case picks its app version.
  cat >"$BATS_TEST_TMPDIR/bin/helm" <<'SH'
#!/usr/bin/env bash
echo "$*" >>"$CALLS"
while [ $# -gt 0 ]; do [ "$1" = --version ] && version=$2; shift; done
[ "${version#*-}" != missing ] || { echo "not found" >&2; exit 1; }
echo "appVersion: \"${version#*-}\""
SH
  chmod +x "$BATS_TEST_TMPDIR/bin/helm"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH" CALLS=$BATS_TEST_TMPDIR/calls
  touch "$CALLS"
  cd "$repo" || exit
  git init -q -b main .
}

catalog() { # version [repoURL] -> commits a catalog with one chart at that version
  printf 'catalog:\n  - name: a\n    chart: a\n    repoURL: %s\n    version: "%s"\n  - name: same\n    chart: same\n    repoURL: https://x.test\n    version: 1-1.0.0\n' "${2:-https://x.test}" "$1" >cluster/values.yaml
  git add -A && git -c user.name=t -c user.email=t@x.test commit -qm "$1"
}

check() { # from-app to-app [repoURL]
  catalog "1-$1" "${3:-}"
  catalog "2-$2" "${3:-}"
  run scripts/check-chart-apps HEAD~1
}

@test "app minor and patch updates pass" {
  check 1.2.3 1.3.0
  [ "$status" -eq 0 ]
  check v0.4.1 v0.4.2
  [ "$status" -eq 0 ]
}

@test "a new app major fails, naming the entry, both versions, and the title to use" {
  check v1.9.0 v2.0.0
  [ "$status" -ne 0 ]
  [[ "$output" == *"a: "*v1.9.0*v2.0.0* ]]
  [[ "$output" == *"fix(deps)"* ]]
}

@test "a new minor of an app below 1.0 fails" {
  check 0.4.1 0.5.0
  [ "$status" -ne 0 ]
}

@test "app versions that aren't numbers fail when they differ, and pass when they don't" {
  check main nightly
  [ "$status" -ne 0 ]
  check main main
  [ "$status" -eq 0 ]
}

@test "a chart that can't be read fails" {
  check 1.0.0 missing
  [ "$status" -ne 0 ]
}

@test "an OCI chart is read from its registry" {
  check 1.0.0 1.1.0 oci://x.test/charts
  [ "$status" -eq 0 ]
  grep -q 'show chart oci://x.test/charts/a --version 2-1.1.0' "$CALLS"
}

@test "unchanged and new entries aren't looked up" {
  catalog 1-1.0.0
  yq -i '.catalog += [{"name": "new", "chart": "new", "repoURL": "https://x.test", "version": "1-9.0.0"}]' cluster/values.yaml
  git -c user.name=t -c user.email=t@x.test commit -qam new
  run scripts/check-chart-apps HEAD~1
  [ "$status" -eq 0 ]
  [ ! -s "$CALLS" ]
}
