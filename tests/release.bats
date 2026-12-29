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
  # gh only records the releases it was asked to make, and finds those again.
  mkdir "$BATS_TEST_TMPDIR/bin"
  cat >"$BATS_TEST_TMPDIR/bin/gh" <<'EOF'
#!/usr/bin/env bash
if [ "$2" = view ]; then
  grep -qs "release create $3 " "$GH_LOG"
else
  echo "$*" >>"$GH_LOG"
fi
EOF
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

# cog proposes the next patch even when HEAD is already tagged, so a rerun would publish an empty release.
@test "rerunning on a released commit makes no second tag or release" {
  git commit -q --allow-empty -m 'fix: a bug'
  "$root/scripts/release"
  run "$root/scripts/release"
  [ "$status" -eq 0 ]
  [[ "$output" == *"already released as v0.0.1"* ]]
  [ "$(git tag)" = v0.0.1 ]
  [ "$(cat "$GH_LOG")" = "release create v0.0.1 --verify-tag --generate-notes" ]
}

@test "rerunning after the tag was pushed but the release failed publishes that release" {
  git commit -q --allow-empty -m 'fix: a bug'
  git tag v0.0.1 && git push -q origin v0.0.1
  run "$root/scripts/release"
  [ "$status" -eq 0 ]
  [ "$(git tag)" = v0.0.1 ]
  [ "$(cat "$GH_LOG")" = "release create v0.0.1 --verify-tag --generate-notes" ]
}

@test "a tag that isn't a version doesn't count as released" {
  git commit -q --allow-empty -m 'fix: a bug'
  git tag vendor-x
  run "$root/scripts/release"
  [ "$status" -eq 0 ]
  [ "$(cat "$GH_LOG")" = "release create v0.0.1 --verify-tag --generate-notes" ]
}

@test "CI runs the release only for main pushes, after the required check passes" {
  ci=$root/.github/workflows/ci.yaml
  [ "$(yq '.jobs.release.needs' "$ci")" = lint-test ]
  [ "$(yq '.jobs.release.if' "$ci")" = "github.event_name == 'push' && github.ref == 'refs/heads/main'" ]
  [ "$(yq '.jobs.release.permissions.contents' "$ci")" = write ]
  [ "$(yq '.permissions.contents' "$ci")" = read ]
}
