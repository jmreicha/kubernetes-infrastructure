# The spec's Catalog (root.yass.yaml) and the chart's catalog (cluster/values.yaml) agree.
setup() {
  cd "$BATS_TEST_DIRNAME/.." || exit
}

# "name repoURL namespace layer providers wave category" per entry, sorted; providers comma-joined and sorted.
spec_rows() {
  yq -N -r 'select(.design == "Catalog") | .content | to_entries | .[] | [.key, .value.repoURL, .value.namespace, .value.layer, (.value.providers | split(",") | sort | join(",")), .value.wave, .value.category] | join(" ")' root.yass.yaml | sed '/^$/d' | sort
}
values_rows() {
  yq -r '.catalog[] | [.name, .repoURL, .namespace, .layer, (.providers | sort | join(",")), .wave, .category] | join(" ")' cluster/values.yaml | sort
}

@test "every catalog entry matches the spec's Catalog" {
  [ -n "$(spec_rows)" ]
  diff <(spec_rows) <(values_rows)
}

@test "every opt-in entry is enabled in at least one example, so the checks render it" {
  opt_in=$(yq '.catalog[] | select(.optIn) | .name' cluster/values.yaml | sort)
  [ -n "$opt_in" ]
  missing=$(comm -23 <(echo "$opt_in") <(yq -N '.enable // [] | .[]' examples/*.yaml | sort -u))
  [ -z "$missing" ] || {
    echo "enabled in no example: $missing"
    return 1
  }
}

@test "the examples' comment lists every opt-in entry" {
  for f in examples/*.yaml; do
    comment=$(sed -n '/^# What this cluster runs/,/^[^#]/p' "$f")
    while read -r name; do
      grep -qE "(^|[ ,])$name([ ,.:]|$)" <<<"$comment" || {
        echo "$f doesn't mention $name"
        return 1
      }
    done < <(yq '.catalog[] | select(.optIn) | .name' cluster/values.yaml)
  done
}
