# The risk check renders the base commit with today's scripts, so they must find the platform's
# own Applications by that commit's gitRepo, not by a repo name that a rename changes.

@test "render and verify-api find the platform's own Applications by gitRepo, not by name" {
  run grep -n 'kubernetes-platform\|kubernetes-infrastructure' scripts/render scripts/verify-api
  [ "$status" -eq 1 ]
  grep -q 'gitRepo' scripts/render
  grep -q 'gitRepo' scripts/verify-api
}
