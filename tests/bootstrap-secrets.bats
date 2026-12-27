# scripts/bootstrap-cluster: secret seeding (docs/spec/bootstrap SecretSeed). Add-on Secrets come
# from the cluster's config folder (ConfigSecrets), so the bootstrap seeds only what Argo CD needs first.
# shellcheck source=bootstrap_helpers.bash
source "$BATS_TEST_DIRNAME/bootstrap_helpers.bash"

@test "seeds only the Connect Secrets" {
  run scripts/bootstrap-cluster "$work/clusters/baremetal.yaml"
  [ "$status" -eq 0 ]
  [ "$(yq -N 'select(.kind == "Secret") | .metadata.name' "$APPLIED" | sort | xargs)" = "onepassword-token op-credentials" ]
}

@test "reads no add-on reference from 1Password" {
  for c in baremetal eks; do
    : >"$CALLS"
    run scripts/bootstrap-cluster "$work/clusters/$c.yaml"
    [ "$status" -eq 0 ]
    [ "$(grep -c '^op read' "$CALLS")" -eq 2 ] || {
      grep '^op read' "$CALLS"
      return 1
    }
    refute grep -qE '^op read .*(kargo|cloudflare|grafana|velero|keycloak|authentik|agent)' "$CALLS"
  done
}

@test "never signs in to Argo CD or generates a token; a Job does that in the platform layer" {
  run scripts/bootstrap-cluster "$work/clusters/baremetal.yaml"
  [ "$status" -eq 0 ]
  refute grep -qE 'kubectl .*exec|generate-token|argocd-initial-admin-secret' "$CALLS"
}
