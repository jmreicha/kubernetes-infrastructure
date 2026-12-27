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

# The keys policies/values.rego accepts, minus those that only other providers use.
settings_for() { # provider
  local skip
  case $1 in
    eks) skip='lbIpPool|pullThroughCacheIp|nfs|democraticCsi|defaultStorageClass' ;;
    baremetal) skip='region|vpcId' ;;
    doks) skip='apiServerHost|apiServerPort|region|vpcId|lbIpPool|pullThroughCacheIp|nfs|democraticCsi|defaultStorageClass' ;;
  esac
  sed -n '/^allowed_keys := {/,/^}/p' policies/values.rego | grep -oE '"[a-zA-Z]+"' | tr -d '"' | grep -vxE "$skip" | sort
}

@test "each complete example shows exactly the settings its provider supports, set or commented out" {
  for p in eks baremetal doks; do
    [ "$(settings_for $p | wc -l)" -gt 10 ]
    diff <(settings_for $p) <(grep -oE '^(# )?[a-zA-Z]+:' "examples/$p-complete.yaml" | tr -d '#: ' | sort -u)
  done
}

@test "each complete example shows exactly the opt-in entries its provider offers, enabled or commented out" {
  for p in eks baremetal doks; do
    offered=$(p=$p yq '.catalog[] | select(.optIn and (.providers | contains([strenv(p)]))) | .name' cluster/values.yaml | sort)
    [ -n "$offered" ]
    diff <(echo "$offered") <(sed -n '/^enable:/,/^[a-z]/p' "examples/$p-complete.yaml" | grep -oE '^  (# )?- [a-z0-9-]+' | sed 's/.*- //' | sort)
  done
}

# The complete example with every commented-out setting and entry turned on, conflicts included.
uncommented() { sed -E 's/^( *)# ( *(- [a-z0-9-]+( |$)|[a-z][a-zA-Z0-9]*:( |$)))/\1\2/' "examples/$1-complete.yaml"; }

# Entries that can't be enabled together, one group per line.
conflicts='kube-prometheus-stack victoria-metrics-k8s-stack
longhorn rook local-path-provisioner
argocd-agent argocd-agent-principal'

@test "a complete example leaves an entry off only when a conflicting one is enabled" {
  for p in eks baremetal doks; do
    on=$(yq '.enable[]' "examples/$p-complete.yaml")
    for name in $(uncommented $p | yq '.enable[]' | grep -vxF "$on"); do
      group=$(grep -wE "$name" <<<"$conflicts" | tr ' ' '\n')
      [ -n "$group" ] && grep -qxF "$group" <<<"$on" || {
        echo "$p-complete.yaml leaves $name off, but nothing it enables conflicts with it"
        return 1
      }
    done
  done
}

@test "every commented-out choice in a complete example is valid once swapped in" {
  for p in eks baremetal doks; do
    on=$(yq '.enable[]' "examples/$p-complete.yaml")
    off=$(uncommented $p | yq '.enable[]' | grep -vxF "$on")
    [ -n "$off" ]
    choices=$off
    [ $p != baremetal ] || choices+=$'\ndefaultStorageClass'
    for name in $choices; do
      # defaultStorageClass replaces the same entries that longhorn does.
      group=$(grep -wE "${name/defaultStorageClass/longhorn}" <<<"$conflicts" | tr ' ' '\n')
      enable=$(
        grep -vxF "$group" <<<"$on"
        [ $name = defaultStorageClass ] || echo "$name"
      )
      uncommented $p | enable=$enable yq '.enable = (strenv(enable) | split("\n"))' >"$BATS_TEST_TMPDIR/$p-complete.yaml"
      [ $name = defaultStorageClass ] || yq -i 'del(.defaultStorageClass)' "$BATS_TEST_TMPDIR/$p-complete.yaml"
      grep -qx argocd-agent <<<"$enable" || yq -i 'del(.argocdAgent)' "$BATS_TEST_TMPDIR/$p-complete.yaml"
      run scripts/check-values "$BATS_TEST_TMPDIR/$p-complete.yaml"
      [ "$status" -eq 0 ] || {
        echo "$p with $name: $output"
        return 1
      }
    done
  done
}

@test "a complete example shows every field of its settings that the spec or another example has" {
  fields() { uncommented "$1" | yq -o json | jq -r 'paths | map(select(type == "string")) | select(length > 1) | join(".")' | sort -u; }
  fields eks >"$BATS_TEST_TMPDIR/all"
  fields baremetal >>"$BATS_TEST_TMPDIR/all"
  fields doks >>"$BATS_TEST_TMPDIR/all"
  # The spec names nested fields too, so one missing from every example still counts.
  grep -oE '`[a-z][A-Za-z]*\.[A-Za-z]+`' docs/spec/values.yass.yaml | tr -d '`' >>"$BATS_TEST_TMPDIR/all"
  for p in eks baremetal doks; do
    settings=$(settings_for $p)
    missing=$(comm -23 <(sort -u "$BATS_TEST_TMPDIR/all" | grep -E "^($(tr '\n' '|' <<<"$settings" | sed 's/|$//'))\.") <(fields $p))
    [ -z "$missing" ] || {
      echo "$p-complete.yaml leaves out: $missing"
      return 1
    }
  done
}

@test "the Catalog's install column matches how the chart decides" {
  spec=$(yq -N 'select(.design == "Catalog") | .content | to_entries | .[] | .key + " " + (.value.install | sub("^with .*"; "with"))' root.yass.yaml | sort)
  chart=$(yq '.catalog' cluster/values.yaml -o json | jq -r '.[] | .name + " " + (if .optIn then "enable" elif .when then "with" else "always" end)' | sort)
  [ -n "$spec" ]
  diff <(echo "$spec") <(echo "$chart")
}

@test "a CRDs entry is pinned to the same release as the controller it serves" {
  n=0
  for crds in $(yq '.catalog[].name | select(test("-crds$"))' cluster/values.yaml); do
    main=${crds%-crds}
    versions=$(crds=$crds main=$main yq '.catalog[] | select(.name == strenv(crds) or .name == strenv(main)) | .version' cluster/values.yaml)
    # prometheus-operator-crds serves other charts, so it has no controller entry.
    [ "$(wc -l <<<"$versions")" -eq 2 ] || continue
    n=$((n + 1))
    [ "$(sort -u <<<"$versions" | wc -l)" -eq 1 ] || {
      echo "$crds and $main differ: $versions"
      return 1
    }
  done
  [ "$n" -gt 0 ]
}

@test "agent-sandbox runs the controller image of the release its chart comes from" {
  pin=$(yq '.catalog[] | select(.name == "agent-sandbox") | .version' cluster/values.yaml)
  tag=$(helm template c cluster -f examples/doks-minimal.yaml --set 'layer=platform,enable={agent-sandbox}' | yq 'select(.metadata.name == "agent-sandbox" and .kind == "Application") | .spec.source.helm.valuesObject.image.tag')
  [ -n "$pin" ]
  [ "$tag" = "$pin" ]
}

@test "an entry the Catalog installs with others names what its condition checks" {
  while read -r name with; do
    when=$(name=$name yq '.catalog[] | select(.name == strenv(name)) | .when' cluster/values.yaml)
    case $when in
      *apps.metricsStack*) when=$(sed -n '/define "apps.metricsStack"/,/end -}}$/p' cluster/templates/_helpers.tpl) ;;
    esac
    for other in ${with// or / }; do
      grep -qiw -- "$other" <<<"$when" || {
        echo "$name: its condition doesn't check $other"
        return 1
      }
    done
  done < <(yq -N 'select(.design == "Catalog") | .content | to_entries | .[] | select(.value.install == "with *") | .key + " " + (.value.install | sub("^with "; ""))' root.yass.yaml)
}

@test "every example names its cluster after its file" {
  for f in examples/*.yaml; do
    [ "$(yq .clusterName "$f")" = "$(basename "$f" .yaml)" ]
  done
}

@test "a minimal example carries nothing the values policy doesn't require" {
  for f in examples/*-minimal.yaml; do
    scripts/check-values "$f"
    for key in $(yq 'keys | .[]' "$f"); do
      key=$key yq 'del(.[strenv(key)])' "$f" >"$BATS_TEST_TMPDIR/less.yaml"
      if scripts/check-values "$BATS_TEST_TMPDIR/less.yaml" >/dev/null; then
        echo "$f doesn't need $key"
        return 1
      fi
    done
    for name in $(yq '.enable // [] | .[]' "$f"); do
      name=$name yq '.enable -= [strenv(name)]' "$f" >"$BATS_TEST_TMPDIR/less.yaml"
      if scripts/check-values "$BATS_TEST_TMPDIR/less.yaml" >/dev/null; then
        echo "$f doesn't need $name"
        return 1
      fi
    done
  done
}

# scripts/catalog-docs in a scratch repo, with the Catalog's zot row changed by a sed expression.
generate_with() {
  repo=$BATS_TEST_TMPDIR/repo
  mkdir -p "$repo/docs" "$repo/scripts"
  cp scripts/catalog-docs "$repo/scripts/"
  sed -E "/^  zot:/$1" root.yass.yaml >"$repo/root.yass.yaml"
  echo old >"$repo/docs/catalog.md"
  run "$repo/scripts/catalog-docs"
}

@test "the catalog page is tracked, so its links can't break" {
  git ls-files --error-unmatch docs/catalog.md
}

@test "the catalog page generator writes every entry" {
  generate_with 's/x^//'
  [ "$status" -eq 0 ]
  for name in $(yq '.catalog[].name' cluster/values.yaml); do
    grep -q "^| \`$name\` " "$repo/docs/catalog.md" || {
      echo "missing $name"
      return 1
    }
  done
}

@test "the catalog page generator rejects a bad row, naming it, and leaves the page alone" {
  for change in 's/, +about: "[^"]*"//' 's/install: "enable"/install: "enabled"/' 's/providers: "baremetal"/providers: "baremtal"/'; do
    generate_with "$change"
    # A change that matches nothing would test the good row.
    if cmp -s root.yass.yaml "$repo/root.yass.yaml"; then
      echo "matched nothing: $change"
      return 1
    fi
    [ "$status" -ne 0 ] || {
      echo "accepted: $change"
      return 1
    }
    [[ "$output" == *zot* ]]
    [ "$(cat "$repo/docs/catalog.md")" = old ]
    [ "$(ls "$repo/docs")" = catalog.md ]
  done
}

@test "a failed formatter leaves the catalog page alone" {
  mkdir "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\nexit 3\n' >"$BATS_TEST_TMPDIR/bin/oxfmt"
  chmod +x "$BATS_TEST_TMPDIR/bin/oxfmt"
  PATH="$BATS_TEST_TMPDIR/bin:$PATH" generate_with 's/x^//'
  [ "$status" -ne 0 ]
  [ "$(cat "$repo/docs/catalog.md")" = old ]
  [ "$(ls "$repo/docs")" = catalog.md ]
}
