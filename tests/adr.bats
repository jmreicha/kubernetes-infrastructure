# Decisions live in docs/adr (adrs tool), not in design.md, so the two can't drift.
bats_require_minimum_version 1.5.0

setup() {
  cd "$BATS_TEST_DIRNAME/.." || exit
}

@test "design.md has no decisions table and points at docs/adr" {
  run ! grep -qE '^\| *# *\| *Decision' docs/design.md
  grep -q '(adr/)' docs/design.md
}

# adrs before 0.15.1 wrote updated frontmatter lists flush left, which oxfmt then rewrote (adrs#525).
@test "adrs writes superseded-by links in the indented style oxfmt keeps" {
  cd "$BATS_TEST_TMPDIR"
  adrs --ng init doc/adr >/dev/null
  adrs --ng new --no-edit --supersedes 1 "Use Postgres" >/dev/null
  grep -qx '  - target: 2' doc/adr/0001-*.md
}
