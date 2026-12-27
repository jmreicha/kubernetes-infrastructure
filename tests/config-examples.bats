# examples/config: one ExternalSecret for every Secret the config folder supplies (docs/spec/bootstrap ConfigSecrets).
setup() { cd "$BATS_TEST_DIRNAME/.." || exit; }

@test "every Secret the spec names has an example ExternalSecret" {
  want=$(yq 'select(.spec == "ConfigSecrets") | .RETURN[].MUST' docs/spec/bootstrap.yass.yaml | grep -oE 'Secrets? `[a-z0-9-]+`((,| and|, and) `[a-z0-9-]+`)*' | grep -oE '`[a-z0-9-]+`' | tr -d '`' | sort -u)
  [ -n "$want" ]
  have=$(yq -N 'select(.kind == "ExternalSecret") | .spec.target.name // .metadata.name' examples/config/*.yaml | sort -u)
  missing=$(comm -23 <(echo "$want") <(echo "$have"))
  [ -z "$missing" ] || {
    echo "no example for: $missing"
    return 1
  }
}

@test "every example reads through the one ClusterSecretStore, backed by Connect's token" {
  store=$(yq -N 'select(.kind == "ClusterSecretStore") | .metadata.name' examples/config/*.yaml)
  [ "$(wc -l <<<"$store")" -eq 1 ]
  [ "$(yq -N 'select(.kind == "ClusterSecretStore") | .spec.provider.onepassword.auth.secretRef.connectTokenSecretRef | .namespace + "/" + .name' examples/config/*.yaml)" = onepassword/onepassword-token ]
  [ -z "$(store=$store yq -N 'select(.kind == "ExternalSecret" and .spec.secretStoreRef.name != strenv(store)) | .metadata.name' examples/config/*.yaml)" ]
}
