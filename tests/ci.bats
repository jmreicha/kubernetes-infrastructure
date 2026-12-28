# .github/workflows/ci.yaml: the required check stands for every job (docs/spec/verification).
setup() {
  cd "$BATS_TEST_DIRNAME/.." || exit
  ci=.github/workflows/ci.yaml
}

@test "the required check waits for every other job, and fails unless all of them succeeded" {
  gate=$(yq '.jobs | to_entries[] | select(.value.name == "Lint/Test") | .key' "$ci")
  [ -n "$gate" ]
  # Jobs that run after the gate (the release) aren't part of it, and neither is the one a person may merge past (ADR 88).
  others=$(gate=$gate yq '[.jobs | to_entries[] | select(.key != strenv(gate) and .value.needs != strenv(gate) and .key != "chart-apps") | .key] | sort | join(" ")' "$ci")
  [ -n "$others" ]
  [ "$(gate=$gate yq '[.jobs[strenv(gate)].needs[]] | sort | join(" ")' "$ci")" = "$others" ]
  # Without always(), a failed job skips this one, and GitHub counts a skipped check as passed.
  [ "$(gate=$gate yq '.jobs[strenv(gate)].if' "$ci")" = 'always()' ]
  step=$(gate=$gate yq '.jobs[strenv(gate)].steps[0].run' "$ci")
  NEEDS='{"a":{"result":"success"},"b":{"result":"success"}}' bash -c "$step"
  for r in failure cancelled skipped; do
    run env NEEDS="{\"a\":{\"result\":\"success\"},\"b\":{\"result\":\"$r\"}}" bash -c "$step"
    [ "$status" -ne 0 ]
  done
}

@test "CI runs every manual-stage hook" {
  want=$(yq '[.repos[].hooks[] | select((.stages // [])[] == "manual") | .id] | sort | join(" ")' .pre-commit-config.yaml)
  [ -n "$want" ]
  [ "$(yq '[.jobs[].strategy.matrix.hook[]] | sort | join(" ")' "$ci")" = "$want" ]
}
