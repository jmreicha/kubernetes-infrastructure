# The cluster root as bootstrap applies it and as Argo CD then renders it.
setup() { cd "$BATS_TEST_DIRNAME/.." || exit; }

root() { # layer examples-file
  helm template x cluster -f "examples/$2" --set "layer=$1" --set clusterValuesFile=clusters/x.yaml \
    | yq -N 'select(.kind == "Application" and .metadata.name == "cluster")'
}

@test "Argo CD takes over the cluster root bootstrap applied, unchanged" {
  for f in eks-minimal.yaml baremetal-minimal.yaml doks-minimal.yaml; do
    applied=$(root bootstrap "$f")
    [ -n "$applied" ]
    rendered=$(root cluster "$f")
    [ "$applied" = "$rendered" ]
  done
}

@test "a child that ignores its health check counts as Healthy in sync waves too" {
  lua=$(yq '.catalog[] | select(.name == "argo-cd") | .values' cluster/values.yaml \
    | yq '.configs.cm["resource.customizations.health.argoproj.io_Application"]')
  [[ "$lua" == *'argocd.argoproj.io/ignore-healthcheck'* ]]
}
