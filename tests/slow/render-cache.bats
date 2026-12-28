# Concurrent renders against a cold cache don't race on fetching charts (slow tier).
setup() {
  cd "$BATS_TEST_DIRNAME/../.." || exit
  export CHART_CACHE=$BATS_TEST_TMPDIR/charts GIT_CACHE=$BATS_TEST_TMPDIR/git
}

@test "four parallel renders of git- and Helm-sourced charts all succeed from a cold cache" {
  # baremetal: git and Helm charts without EKS's public.ecr.aws ones, whose anonymous data limit
  # GitHub's shared runners exhaust (429 "Data limit exceeded"), which no retry outlasts.
  # gatekeeper adds templates from a second git repo.
  yq '.components.gatekeeper = {}' examples/baremetal-minimal.yaml >"$BATS_TEST_TMPDIR/baremetal-minimal.yaml"
  for i in 1 2 3 4; do
    scripts/render "$BATS_TEST_TMPDIR/baremetal-minimal.yaml" "$BATS_TEST_TMPDIR/out$i" >"$BATS_TEST_TMPDIR/log$i" 2>&1 || touch "$BATS_TEST_TMPDIR/failed$i" &
  done
  wait
  # Show why a render failed; CI's intermittent failures were otherwise silent.
  for i in 1 2 3 4; do [ ! -e "$BATS_TEST_TMPDIR/failed$i" ] || tail -20 "$BATS_TEST_TMPDIR/log$i"; done
  [ -z "$(ls "$BATS_TEST_TMPDIR"/failed* 2>/dev/null)" ]
  [ -s "$BATS_TEST_TMPDIR/out1/charts/gatekeeper-templates-psp.yaml" ]
}
