# Every container image the catalog pins by hand exists (slow: asks each registry).
# Rendering can't tell: a tag that was never published only fails once a node pulls it.
@test "every pinned image is published for the nodes' architecture" {
  cd "$BATS_TEST_DIRNAME/../.." || exit
  # The line under each renovate comment holds the tag, alone or after the image name.
  pins=$(awk '/renovate: datasource=docker/ { sub(/.*depName=/, ""); image=$1; getline; sub(/.*:[ ]*/, ""); print image ":" $1 }' cluster/values.yaml | sort -u)
  [ -n "$pins" ]
  missing=()
  for image in $pins; do
    docker manifest inspect "$image" 2>/dev/null | jq -e '[.manifests[]?.platform | select(.os == "linux" and .architecture == "amd64")] | length > 0' >/dev/null \
      || missing+=("$image")
  done
  [ ${#missing[@]} -eq 0 ] || {
    echo "not published for linux/amd64: ${missing[*]}"
    false
  }
}
