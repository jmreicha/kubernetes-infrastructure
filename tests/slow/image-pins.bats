# Every container image the catalog pins by hand exists (slow: asks each registry).
# Rendering can't tell: a tag that was never published only fails once a node pulls it.
@test "every pinned image is published for the nodes' architecture" {
  cd "$BATS_TEST_DIRNAME/../.." || exit
  # The line under each renovate comment holds the tag, alone or after the image name.
  pins=$(awk '/renovate: datasource=docker/ { sub(/.*depName=/, ""); image=$1; getline; sub(/.*:[ ]*/, ""); print image ":" $1 }' cluster/values.yaml | sort -u)
  [ -n "$pins" ]
  failed=()
  for image in $pins; do
    # An unpublished tag and a registry that's down or rate limiting both fail, so keep the reason.
    if ! manifest=$(docker manifest inspect "$image" 2>&1); then
      failed+=("$image: $manifest")
    elif ! jq -e '[.manifests[]?.platform | select(.os == "linux" and .architecture == "amd64")] | length > 0' <<<"$manifest" >/dev/null; then
      failed+=("$image: no linux/amd64 image")
    fi
  done
  [ ${#failed[@]} -eq 0 ] || {
    printf '%s\n' "${failed[@]}"
    false
  }
}
