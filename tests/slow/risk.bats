# scripts/verify-risk end to end: a real base/head pair in a throwaway repo (slow tier).
# shellcheck source=helpers.bash
source "$BATS_TEST_DIRNAME/helpers.bash"

setup() {
  make_repo
}

@test "an unchanged tree passes" {
  run "$repo/scripts/verify-risk" HEAD "$BATS_TEST_TMPDIR/out"
  [ "$status" -eq 0 ]
}

@test "a chart that stops rendering its CRDs fails, because Argo CD prunes them" {
  yq -i '(.catalog[] | select(.name == "external-secrets") | .values) = "installCRDs: false\n"' "$repo/cluster/values.yaml"
  run "$repo/scripts/verify-risk" HEAD "$BATS_TEST_TMPDIR/out"
  [ "$status" -ne 0 ]
  echo "$output" >"$BATS_TEST_TMPDIR/log"
  grep -E "FAIL.*deletes external-secrets/CustomResourceDefinition/" "$BATS_TEST_TMPDIR/log"
}

@test "dropping a whole component passes, and reports the CRDs it leaves behind" {
  yq -i 'del(.catalog[] | select(.name == "external-secrets"))' "$repo/cluster/values.yaml"
  run "$repo/scripts/verify-risk" HEAD "$BATS_TEST_TMPDIR/out"
  [ "$status" -eq 0 ]
  echo "$output" >"$BATS_TEST_TMPDIR/log"
  grep -E "WARN.*stops managing external-secrets/CustomResourceDefinition/" "$BATS_TEST_TMPDIR/log"
}

@test "a base that pins another Helm still renders in CI" {
  yq -i -p toml -o toml '.tools.helm = "4.0.0"' "$repo/mise.toml"
  git -C "$repo" -c user.email=t@t -c user.name=t commit -qam "another helm"
  cp "$BATS_TEST_DIRNAME/../../mise.toml" "$repo/mise.toml"
  CI=true run "$repo/scripts/verify-risk" HEAD "$BATS_TEST_TMPDIR/out"
  [ "$status" -eq 0 ]
}

@test "an accepted risk passes for the change that adds it, and not for a later one" {
  yq -i '(.catalog[] | select(.name == "external-secrets") | .values) = "installCRDs: false\n"' "$repo/cluster/values.yaml"
  cat >"$repo/tests/accepted-risks.yaml" <<'Y'
- finding: deletes external-secrets/CustomResourceDefinition//*
  reason: nothing uses them
Y
  run "$repo/scripts/verify-risk" HEAD "$BATS_TEST_TMPDIR/out"
  echo "$output" >"$BATS_TEST_TMPDIR/log"
  [ "$status" -eq 0 ]
  grep -E "WARN.*accepted: deletes external-secrets/.*nothing uses them" "$BATS_TEST_TMPDIR/log"

  # Once the entry is in the base commit, it's spent, even if someone rewords the reason.
  git -C "$repo" add tests/accepted-risks.yaml
  git -C "$repo" -c user.email=t@t -c user.name=t commit -qm "accept" -- tests/accepted-risks.yaml
  yq -i '.[0].reason = "nothing uses them now"' "$repo/tests/accepted-risks.yaml"
  run "$repo/scripts/verify-risk" HEAD "$BATS_TEST_TMPDIR/out"
  [ "$status" -ne 0 ]
}
