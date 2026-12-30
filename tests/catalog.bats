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
  missing=$(comm -23 <(echo "$opt_in") <(yq -N '.components // {} | keys | .[]' examples/*.yaml | sort -u))
  [ -z "$missing" ] || {
    echo "enabled in no example: $missing"
    return 1
  }
}

# The keys policies/values.rego accepts, minus those that only other providers use.
settings_for() { # provider
  local skip
  case $1 in
    eks) skip='defaultStorageClass' ;;
    baremetal) skip='' ;;
    doks) skip='externalCni|defaultStorageClass' ;;
  esac
  yq '.clusterKeys[]' cluster/values.yaml | grep -vxE "$skip" | sort
}

@test "the chart and the values policy accept the same cluster keys" {
  policy=$(sed -n '/^allowed_keys := {/,/^}/p' policies/values.rego | grep -oE '"[a-zA-Z]+"' | tr -d '"' | sort)
  [ -n "$policy" ]
  diff <(echo "$policy") <(yq '.clusterKeys[]' cluster/values.yaml | sort)
}

@test "the chart accepts every key it defines" {
  keys=$(yq '[.clusterKeys[], .chartKeys[]] | .[]' cluster/values.yaml)
  for key in $(yq 'keys | .[]' cluster/values.yaml); do
    grep -qxF "$key" <<<"$keys" || {
      echo "$key is in neither clusterKeys nor chartKeys"
      return 1
    }
  done
}

@test "each complete example shows exactly the settings its provider supports, set or commented out" {
  for p in eks baremetal doks; do
    [ "$(settings_for $p | wc -l)" -gt 5 ]
    diff <(settings_for $p) <(grep -oE '^(# )?[a-zA-Z]+:' "examples/$p-complete.yaml" | tr -d '#: ' | sort -u)
  done
}

@test "each complete example shows exactly the opt-in entries its provider offers, enabled or commented out" {
  for p in eks baremetal doks; do
    offered=$(p=$p yq '.catalog[] | select(.optIn and (.providers | contains([strenv(p)]))) | .name' cluster/values.yaml | sort)
    [ -n "$offered" ]
    shown=$(uncommented $p | yq '.components | keys | .[]' | sort)
    # An always-installed entry may be shown too, to change it.
    optional=$(yq '.catalog[] | select(.optIn) | .name' cluster/values.yaml | sort)
    diff <(echo "$offered") <(comm -12 <(echo "$shown") <(echo "$optional"))
  done
}

# The complete example with every commented-out setting and entry turned on, conflicts included.
uncommented() { sed -E 's/^( *)# ( *[a-z][a-zA-Z0-9-]*:( |$))/\1\2/' "examples/$1-complete.yaml"; }

# Entries that can't be enabled together, one group per line.
conflicts='kube-prometheus-stack victoria-metrics-k8s-stack
longhorn rook local-path-provisioner
argocd-agent argocd-agent-principal'

opt_in_of() { yq '.catalog[] | select(.optIn) | .name' cluster/values.yaml | grep -xF "$(yq '.components | keys | .[]')"; }

@test "a complete example leaves an entry off only when a conflicting one is enabled" {
  for p in eks baremetal doks; do
    on=$(yq '.components | keys | .[]' "examples/$p-complete.yaml")
    for name in $(uncommented $p | opt_in_of | grep -vxF "$on"); do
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
    on=$(yq '.components | keys | .[]' "examples/$p-complete.yaml")
    off=$(uncommented $p | yq '.components | keys | .[]' | grep -vxF "$on")
    [ -n "$off" ]
    choices=$off
    [ $p != baremetal ] || choices+=$'\ndefaultStorageClass'
    for name in $choices; do
      # defaultStorageClass replaces the same entries that longhorn does.
      group=$(grep -wE "${name/defaultStorageClass/longhorn}" <<<"$conflicts" | tr ' ' '\n')
      keep=$(
        if [ -n "$group" ]; then grep -vxF "$group" <<<"$on"; else echo "$on"; fi
        [ $name = defaultStorageClass ] || echo "$name"
      )
      uncommented $p | keep=$keep yq '.components |= pick(strenv(keep) | split("\n"))' >"$BATS_TEST_TMPDIR/$p-complete.yaml"
      [ $name = defaultStorageClass ] || yq -i 'del(.defaultStorageClass)' "$BATS_TEST_TMPDIR/$p-complete.yaml"
      # Replaces cilium and what only it provides, which the values policy's own tests cover.
      yq -i 'del(.externalCni)' "$BATS_TEST_TMPDIR/$p-complete.yaml"
      run scripts/check-values "$BATS_TEST_TMPDIR/$p-complete.yaml"
      [ "$status" -eq 0 ] || {
        echo "$p with $name: $output"
        return 1
      }
    done
  done
}

@test "a complete example shows every setting of its components that the policy accepts" {
  # Give every entry a bogus key: the policy's message then lists the keys it accepts there.
  for p in eks baremetal doks; do
    p=$p yq -o json '{"provider": strenv(p), "components": (.catalog | map({"key": .name, "value": {"bogus": 1}}) | from_entries)}' cluster/values.yaml >"$BATS_TEST_TMPDIR/all.json"
    run scripts/check-values "$BATS_TEST_TMPDIR/all.json"
    accepted=$(sed -nE 's/.*components\.([a-z0-9-]+): unknown key bogus; allowed: \[(.*)\].*/\1 \2/p' <<<"$output" | tr -d '",' \
      | while read -r name keys; do for key in $keys; do echo "$name $key"; done; done | grep -vE ' (version|monitor|values|labels)$')
    [ "$(wc -l <<<"$accepted")" -gt 10 ]
    offered=$(p=$p yq '.catalog[] | select(.providers | contains([strenv(p)])) | .name' cluster/values.yaml)
    missing=$(comm -23 <(grep -E "^($(tr '\n' '|' <<<"$offered" | sed 's/|$//')) " <<<"$accepted" | sort) \
      <(uncommented $p | yq -o json .components | jq -r 'to_entries[] | .key as $c | .value | keys[] | "\($c) \(.)"' | sort))
    [ -z "$missing" ] || {
      echo "$p-complete.yaml leaves out: $missing"
      return 1
    }
  done
}

@test "the e2e cluster's values are valid, since CI doesn't run that tier" {
  run scripts/check-values tests/e2e/cluster.yaml
  [ "$status" -eq 0 ]
}

@test "a complete example shows version, monitor, and values" {
  for p in eks baremetal doks; do
    for key in version monitor values; do
      [ "$(uncommented $p | key=$key yq '[.components[] | select(has(strenv(key)))] | length')" -gt 0 ]
    done
  done
}

@test "the Catalog's install column matches how the chart decides" {
  spec=$(yq -N 'select(.design == "Catalog") | .content | to_entries | .[] | .key + " " + (.value.install | sub("^with .*"; "with") | sub("^opt-in or with .*"; "opt-in"))' root.yass.yaml | sort)
  chart=$(yq '.catalog' cluster/values.yaml -o json | jq -r '.[] | .name + " " + (if .optIn then "opt-in" elif .when or .follows then "with" else "always" end)' | sort)
  [ -n "$spec" ]
  diff <(echo "$spec") <(echo "$chart")
}

@test "an entry is pinned to the same release as the entry it follows" {
  pairs=$(yq '.catalog[] | select(.follows) | .name + " " + .follows' cluster/values.yaml)
  [ -n "$pairs" ]
  while read -r name lead; do
    versions=$(name=$name lead=$lead yq '.catalog[] | select(.name == strenv(name) or .name == strenv(lead)) | .version' cluster/values.yaml)
    [ "$(wc -l <<<"$versions")" -eq 2 ]
    [ "$(sort -u <<<"$versions" | wc -l)" -eq 1 ] || {
      echo "$name and $lead differ: $versions"
      return 1
    }
  done <<<"$pairs"
}

@test "a CRDs entry follows the controller it serves" {
  for crds in $(yq '.catalog[].name | select(test("-crds$"))' cluster/values.yaml); do
    main=${crds%-crds}
    # prometheus-operator-crds serves other charts, so it has no controller entry.
    [ -n "$(main=$main yq '.catalog[] | select(.name == strenv(main)) | .name' cluster/values.yaml)" ] || continue
    [ "$(crds=$crds yq '.catalog[] | select(.name == strenv(crds)) | .follows' cluster/values.yaml)" = "$main" ]
  done
}

@test "an entry the Catalog installs with others names what its condition checks" {
  while read -r name with; do
    when=$(name=$name yq '.catalog[] | select(.name == strenv(name)) | .when // .follows' cluster/values.yaml)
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

@test "an entry the Catalog brings in with others names exactly those in installWith" {
  spec=$(yq -N 'select(.design == "Catalog") | .content | to_entries | .[] | select(.value.install == "opt-in or with *") | .key + " " + (.value.install | sub("^opt-in or with "; "") | sub(" or "; " "))' root.yass.yaml | sort)
  chart=$(yq '.catalog[] | select(.installWith) | .name + " " + (.installWith | join(" "))' cluster/values.yaml | sort)
  [ -n "$spec" ]
  diff <(echo "$spec") <(echo "$chart")
  # An unknown name would never bring anything in.
  names=$(yq '.catalog[].name' cluster/values.yaml)
  for with in $(yq '.catalog[].installWith[]' cluster/values.yaml); do grep -qxF -- "$with" <<<"$names"; done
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
    for name in $(yq '.components // {} | keys | .[]' "$f"); do
      name=$name yq 'del(.components[strenv(name)])' "$f" >"$BATS_TEST_TMPDIR/less.yaml"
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
  for change in 's/, +about: "[^"]*"//' 's/install: "opt-in"/install: "optin"/' 's/providers: "baremetal"/providers: "baremtal"/'; do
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
