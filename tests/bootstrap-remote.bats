# scripts/bootstrap-cluster run from its raw URL (docs/spec/bootstrap): outside a checkout it fetches
# its own tree at the cluster's gitRevision, so a values repo needs nothing of this one but a tag.
# shellcheck source=bootstrap_helpers.bash
source "$BATS_TEST_DIRNAME/bootstrap_helpers.bash"

# git that records its arguments and "clones" this checkout's cluster/, policies/, and scripts/.
stub_git() {
  mkdir -p "$work/bin"
  cat >"$work/bin/git" <<'S'
#!/usr/bin/env bash
echo "git $*" >>"$CALLS"
if [ "$3" = clone ]; then
  dest=${*: -1}
  mkdir -p "$dest" && cp -r "$SRC/cluster" "$SRC/policies" "$SRC/scripts" "$dest/"
fi
S
  chmod +x "$work/bin/git"
  export SRC=$PWD PATH="$work/bin:$PATH"
}

@test "piped to bash, it fetches only what it needs at the values' gitRevision, then bootstraps" {
  stub_git
  yq -i '.gitRevision = "v9.9.9"' "$work/clusters/baremetal.yaml"
  run bash -s -- "$work/clusters/baremetal.yaml" --no-wait <scripts/bootstrap-cluster
  [ "$status" -eq 0 ]
  grep -qE '^git -c advice.detachedHead=false clone .*--depth 1 .*--branch v9\.9\.9 .*--sparse https://github.com/jmreicha/kubernetes-infrastructure.git ' "$CALLS"
  grep -qE '^git -C .* sparse-checkout set cluster policies scripts$' "$CALLS"
  grep -q 'helm upgrade --install argo-cd' "$CALLS"
}

@test "without gitRevision it fetches main, the revision Argo CD then tracks" {
  stub_git
  run bash -s -- "$work/clusters/baremetal.yaml" --no-wait <scripts/bootstrap-cluster
  [ "$status" -eq 0 ]
  grep -qE '^git .*clone .*--branch main ' "$CALLS"
}

@test "run from a checkout, it fetches nothing" {
  stub_git
  run scripts/bootstrap-cluster "$work/clusters/baremetal.yaml" --no-wait
  [ "$status" -eq 0 ]
  refute grep -q 'clone' "$CALLS"
}

@test "the cluster root tracks the values' gitRevision" {
  yq -i '.gitRevision = "v9.9.9"' "$work/clusters/baremetal.yaml"
  run scripts/bootstrap-cluster "$work/clusters/baremetal.yaml" --no-wait
  [ "$status" -eq 0 ]
  [ "$(yq -N 'select(.kind == "Application" and .metadata.name == "cluster") | .spec.source.targetRevision' "$APPLIED")" = v9.9.9 ]
}
