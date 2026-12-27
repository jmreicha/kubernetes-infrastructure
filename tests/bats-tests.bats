# scripts/bats-tests: on commit, only the bats files a change can affect run; CI runs them all.
setup() {
  cd "$BATS_TEST_DIRNAME/.." || exit
  all=$(find tests -maxdepth 1 -name '*.bats' | sort)
  # The script reads staged deletions, so whatever this checkout has staged must not count.
  export GIT_INDEX_FILE=$BATS_TEST_TMPDIR/index
  git read-tree HEAD
}

@test "with no changed files, every fast bats file runs" {
  run scripts/bats-tests --list
  [ "$status" -eq 0 ]
  [ "$output" = "$all" ]
}

@test "--slow runs every slow-tier file, whatever changed" {
  run scripts/bats-tests --list --slow
  [ "$status" -eq 0 ]
  [ "$output" = "$(find tests/slow -name '*.bats' | sort)" ]
  [ "$(yq '.repos[].hooks[] | select(.id == "slow-tests") | .entry' .pre-commit-config.yaml)" = "mise exec -- scripts/bats-tests --slow" ]
}

@test "a changed test file runs itself, and the tests that read every test file" {
  run scripts/bats-tests --list tests/ci.bats
  [ "$status" -eq 0 ]
  grep -qx tests/ci.bats <<<"$output"
  grep -qx tests/bats-tests.bats <<<"$output"
  refute_has tests/bootstrap-install.bats
}

@test "a changed script runs the tests that name it, and those of scripts that call it" {
  run scripts/bats-tests --list scripts/talos-registry-patch
  [ "$status" -eq 0 ]
  grep -qx tests/talos-patch.bats <<<"$output"
  refute_has tests/bootstrap-install.bats
  # check-values has no test file of its own; bootstrap-cluster calls it.
  run scripts/bats-tests --list scripts/check-values
  [ "$status" -eq 0 ]
  grep -qx tests/bootstrap-install.bats <<<"$output"
  refute_has tests/talos-patch.bats
}

@test "a changed script or test also runs every test that reads scripts or tests as a whole" {
  # This file's filter guard reads every script and test, but names none of them.
  for f in scripts/talos-registry-patch tests/ci.bats tests/bootstrap_helpers.bash; do
    run scripts/bats-tests --list "$f"
    [ "$status" -eq 0 ]
    grep -qx tests/bats-tests.bats <<<"$output"
  done
  run scripts/bats-tests --list scripts/check-apis
  grep -qx tests/bats-tests.bats <<<"$output"
  refute_has tests/talos-patch.bats
}

@test "a script named only in another's comment, or as a prefix of another's name, doesn't pull in its tests" {
  # bootstrap-cluster mentions talos-cilium-patch in a comment but never calls it.
  run scripts/bats-tests --list scripts/talos-cilium-patch
  [ "$status" -eq 0 ]
  grep -qx tests/talos-patch.bats <<<"$output"
  refute_has tests/bootstrap-install.bats
  run scripts/bats-tests --list scripts/bootstrap
  [ "$status" -eq 0 ]
  refute_has tests/bootstrap-install.bats
}

@test "a change to shared input runs every fast bats file" {
  for f in cluster/values.yaml examples/baremetal-complete.yaml tests/bootstrap_helpers.bash tests/stubs/kubectl; do
    run scripts/bats-tests --list scripts/talos-registry-patch "$f"
    [ "$status" -eq 0 ]
    [ "$output" = "$all" ]
  done
}

@test "files only other suites read select nothing" {
  run scripts/bats-tests --list tests/chart/vpa_test.yaml tests/slow/api.bats
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "a staged deletion or rename counts its old path as changed" {
  unset GIT_INDEX_FILE
  repo=$BATS_TEST_TMPDIR/repo
  mkdir -p "$repo/tests"
  cp -R scripts "$repo/"
  cp tests/*.bats "$repo/tests/"
  git -C "$repo" init -q
  git -C "$repo" add -A
  git -C "$repo" -c user.name=t -c user.email=t@t commit -qm init
  # prek passes the new name of a rename and nothing for a deletion.
  git -C "$repo" mv scripts/check-values scripts/validate-values
  run "$repo/scripts/bats-tests" --list scripts/validate-values
  [ "$status" -eq 0 ]
  grep -qx tests/bootstrap-install.bats <<<"$output"
}

@test "a call early in a long script is found, though grep could stop reading there" {
  repo=$BATS_TEST_TMPDIR/repo
  mkdir -p "$repo/scripts" "$repo/tests"
  cp scripts/bats-tests "$repo/scripts/"
  echo 'exit 0' >"$repo/scripts/callee"
  # Longer than any pipe buffer, so whatever feeds the match is still writing when it's found.
  {
    echo 'scripts/callee'
    yes 'echo filler' | head -n 50000
  } >"$repo/scripts/caller"
  echo '# runs scripts/caller' >"$repo/tests/caller.bats"
  run "$repo/scripts/bats-tests" --list scripts/callee
  [ "$status" -eq 0 ]
  grep -qx tests/caller.bats <<<"$output"
}

@test "the hook sees every file a fast test reads, so the run-everything fallback can fire" {
  files=$(yq '.repos[].hooks[] | select(.id == "bats-tests") | .files' .pre-commit-config.yaml)
  for f in cluster/values.yaml root.yass.yaml mise.toml .github/workflows/ci.yaml .pre-commit-config.yaml docs/adr/0001-x.md tests/tool-versions.env; do
    grep -qE "$files" <<<"$f"
  done
  # Any tracked file a test or script names by path, so a new one can't slip outside the filter.
  git ls-files | grep -v '^archive/' >"$BATS_TEST_TMPDIR/tracked"
  named=$(grep -ohF -f "$BATS_TEST_TMPDIR/tracked" tests/*.bats tests/*.bash scripts/* | sort -u)
  [ -n "$named" ]
  run grep -vE "$files" <<<"$named"
  [ -z "$output" ]
}

@test "BATS_JOBS must be a positive number" {
  BATS_JOBS=0 run scripts/bats-tests tests/adr.bats
  [ "$status" -ne 0 ]
  [[ "$output" == *BATS_JOBS* ]]
}

@test "the hook gets the changed files, one batch at a time" {
  hook='.repos[].hooks[] | select(.id == "bats-tests")'
  # yq's // would turn false into the default too, so compare the raw value.
  [ "$(yq "$hook | .pass_filenames" .pre-commit-config.yaml)" = null ]
  # Parallel batches would each run the selection at once.
  [ "$(yq "$hook | .require_serial" .pre-commit-config.yaml)" = true ]
}

refute_has() { ! grep -qx "$1" <<<"$output"; }
