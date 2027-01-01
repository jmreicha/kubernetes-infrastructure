# scripts/verify-render fails on what it should, end to end (slow tier).
# shellcheck source=helpers.bash
source "$BATS_TEST_DIRNAME/helpers.bash"

setup() {
  make_repo
}

@test "a chart pinned to a missing version fails" {
  yq -i '.components.reloader = {}' "$repo/examples/eks-minimal.yaml"
  yq -i '(.catalog[] | select(.name == "reloader") | .version) = "99.9.9"' "$repo/cluster/values.yaml"
  run "$repo/scripts/verify-render" "$BATS_TEST_TMPDIR/out"
  [ "$status" -ne 0 ]
  [[ "$output" == *"cannot pull reloader"* ]]
}

@test "host access outside a privileged namespace fails" {
  yq -i '.privilegedNamespaces -= ["falco"]' "$repo/cluster/values.yaml"
  yq -i '.components."falco" = {}' "$repo/examples/eks-minimal.yaml"
  run "$repo/scripts/verify-render" "$BATS_TEST_TMPDIR/out"
  [ "$status" -ne 0 ]
  [[ "$output" == *"in baseline namespace falco"* ]]
}

@test "a monitor snippet that renders no monitor fails, even when the fixture doesn't monitor it" {
  yq -i '.components."victoria-metrics-k8s-stack" = {} | .components.reloader = {}' "$repo/examples/eks-minimal.yaml"
  yq -i '(.catalog[] | select(.name == "reloader") | .monitor) = "notAKey: true\n"' "$repo/cluster/values.yaml"
  run "$repo/scripts/verify-render" "$BATS_TEST_TMPDIR/out"
  [ "$status" -ne 0 ]
  [[ "$output" == *"reloader: monitored but renders no"* ]]
}

@test "an unknown field fails, in a built-in kind and in a custom resource" {
  cat >"$repo/cluster/templates/bad.yaml" <<'YAML'
{{- if eq .Values.layer "core" }}
---
apiVersion: v1
kind: Service
metadata: { name: bad-builtin, namespace: argocd }
spec: { notAField: true, ports: [{ port: 80 }] }
---
apiVersion: argoproj.io/v1alpha1
kind: AppProject
metadata: { name: bad-custom, namespace: argocd }
spec: { notAField: true }
{{- end }}
YAML
  run "$repo/scripts/verify-render" "$BATS_TEST_TMPDIR/out"
  [ "$status" -ne 0 ]
  [[ "$output" == *"Service bad-builtin is invalid"* ]]
  [[ "$output" == *"AppProject bad-custom is invalid"* ]]
}
