# API tier catches what only a real kube-apiserver rejects (slow: starts kwok in Docker).
setup() {
  cd "$BATS_TEST_DIRNAME/../.." || exit
  d=$(mktemp -d)
  mkdir -p "$d/bad/charts" "$d/bad/apps"
  echo '{"kubernetesVersion": "1.34"}' >"$d/bad/cluster.json"
  echo '{}' >"$d/bad/bundle.json"
  echo '[{"metadata": {"name": "demo", "annotations": {"argocd.argoproj.io/sync-wave": "2"}}, "spec": {"source": {"repoURL": "https://charts.example.com"}, "destination": {"namespace": "demo"}}}]' >"$d/bad/apps.json"
  for l in cluster core platform; do : >"$d/bad/apps/$l.yaml"; done
}
teardown() { rm -rf "$d"; }

@test "an invalid Deployment fails the API tier" {
  cat >"$d/bad/charts/demo.yaml" <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: demo}
spec:
  selector: {matchLabels: {app: demo}}
  template:
    metadata: {labels: {app: other}}
    spec: {containers: [{name: c, image: busybox}]}
YAML
  run scripts/verify-api "$d"
  [ "$status" -ne 0 ]
  [[ "$output" == *"selector"* ]]
}

# fixture <name> <size type>: ships the Widget CRD with spec.size of that type, and Widget demo with size "big".
crd_fixture() {
  mkdir -p "$d/$1"
  cp -R "$d/bad/." "$d/$1/"
  cat >"$d/$1/charts/demo.yaml" <<YAML
apiVersion: apiextensions.k8s.io/v1
kind: CustomResourceDefinition
metadata: {name: widgets.example.com}
spec:
  group: example.com
  scope: Namespaced
  names: {kind: Widget, plural: widgets, singular: widget}
  versions:
    - name: v1
      served: true
      storage: true
      schema:
        openAPIV3Schema:
          type: object
          properties:
            spec: {type: object, properties: {size: {type: $2}}}
---
apiVersion: example.com/v1
kind: Widget
metadata: {name: demo}
spec: {size: big}
YAML
}

@test "custom resources validate against their CRD, the last copy when fixtures ship different ones" {
  crd_fixture a integer
  crd_fixture b string
  rm -rf "$d/bad"
  run scripts/verify-api "$d"
  [ "$status" -eq 0 ]
  # With only the integer copy, size "big" is rejected.
  rm -rf "$d/b"
  run scripts/verify-api "$d"
  [ "$status" -ne 0 ]
  [[ "$output" == *"spec.size"* ]]
}

@test "a valid Deployment passes the API tier" {
  cat >"$d/bad/charts/demo.yaml" <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: demo}
spec:
  selector: {matchLabels: {app: demo}}
  template:
    metadata: {labels: {app: demo}}
    spec: {containers: [{name: c, image: busybox}]}
YAML
  run scripts/verify-api "$d"
  [ "$status" -eq 0 ]
}
