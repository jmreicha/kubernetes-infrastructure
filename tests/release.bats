# scripts/release: tag the next version from conventional commits, with no bump commit on protected main.
setup() {
  root=$(cd "$BATS_TEST_DIRNAME/.." && pwd)
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t GH_LOG=$BATS_TEST_TMPDIR/gh.log
  git init -q --bare "$BATS_TEST_TMPDIR/origin.git"
  git init -q -b main "$BATS_TEST_TMPDIR/repo"
  cd "$BATS_TEST_TMPDIR/repo" || exit
  cp "$root/cog.toml" .
  git add cog.toml && git commit -qm 'chore: init'
  git remote add origin "$BATS_TEST_TMPDIR/origin.git"
  # gh only records the release it was asked to make.
  mkdir "$BATS_TEST_TMPDIR/bin"
  printf '#!/usr/bin/env bash\necho "$*" >>"$GH_LOG"\n' >"$BATS_TEST_TMPDIR/bin/gh"
  chmod +x "$BATS_TEST_TMPDIR/bin/gh"
  PATH=$BATS_TEST_TMPDIR/bin:$PATH
}

@test "a feat tags the next minor version, pushes the tag, and releases it" {
  git commit -q --allow-empty -m 'feat: a thing'
  run "$root/scripts/release"
  [ "$status" -eq 0 ]
  [ "$(git tag)" = v0.1.0 ]
  [ "$(git -C "$BATS_TEST_TMPDIR/origin.git" tag)" = v0.1.0 ]
  [ "$(cat "$GH_LOG")" = "release create v0.1.0 --verify-tag --generate-notes" ]
}

@test "the tag lands on HEAD without a bump commit, since main is protected" {
  git commit -q --allow-empty -m 'fix: a bug'
  head=$(git rev-parse HEAD)
  run "$root/scripts/release"
  [ "$status" -eq 0 ]
  [ "$(git rev-parse HEAD)" = "$head" ]
  [ "$(git tag)" = v0.0.1 ]
  [ "$(git rev-list -n1 v0.0.1)" = "$head" ]
}

@test "nothing to bump is a success with no tag or release" {
  git tag v0.1.0
  git commit -q --allow-empty -m 'chore: tidy'
  run "$root/scripts/release"
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing to release"* ]]
  [ "$(git tag)" = v0.1.0 ]
  [ ! -e "$GH_LOG" ]
}

@test "CI runs the release only for main pushes, after the required check passes" {
  ci=$root/.github/workflows/ci.yaml
  [ "$(yq '.jobs.release.needs' "$ci")" = lint-test ]
  [ "$(yq '.jobs.release.if' "$ci")" = "github.event_name == 'push' && github.ref == 'refs/heads/main'" ]
  [ "$(yq '.jobs.release.permissions.contents' "$ci")" = write ]
  [ "$(yq '.permissions.contents' "$ci")" = read ]
}
