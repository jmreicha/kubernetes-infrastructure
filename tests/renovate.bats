# Every pin is reachable by a Renovate regex manager (GitOpsConventions: Renovate owns versions).
setup() { cd "$BATS_TEST_DIRNAME/.." || exit; }

matches() { # file -> one "depName packageName currentValue" line per match, all custom managers
  node -e '
    const fs = require("fs");
    const cfg = eval("(" + fs.readFileSync(".github/renovate.json5", "utf8") + ")");
    const file = process.argv[1], text = fs.readFileSync(file, "utf8");
    for (const m of cfg.customManagers) {
      if (!m.managerFilePatterns.some(p => new RegExp(p.slice(1, -1)).test(file))) continue;
      for (const s of m.matchStrings) for (const x of text.matchAll(new RegExp(s, "g")))
        console.log([x.groups.depName || m.depNameTemplate, x.groups.packageName || x.groups.registryUrl || m.packageNameTemplate || x.groups.depName, x.groups.currentValue || x.groups.currentDigest, m.datasourceTemplate || x.groups.datasource].join(" "));
    }' "$1"
}

@test "every catalog version and pinned image is matched exactly once" {
  want=$(($(yq '.catalog | length' cluster/values.yaml) + $(grep -c '# renovate: datasource=' cluster/values.yaml)))
  [ "$(matches cluster/values.yaml | wc -l | tr -d ' ')" = "$want" ]
}

# The catalog's own pin, so Renovate's bumps don't have to edit this test too.
pin() { yq ".catalog[] | select(.name == \"$1\") | .version" cluster/values.yaml; }

@test "OCI, https, and git entries each resolve to the right package" {
  out=$(matches cluster/values.yaml)
  grep -qx "provider-cloudnative-pg ghcr.io/openeverest/charts $(pin openeverest-provider-cloudnative-pg) docker" <<<"$out"
  grep -qx "openeverest ghcr.io/openeverest/charts $(pin openeverest) docker" <<<"$out"
  grep -qx "cilium https://helm.cilium.io $(pin cilium) helm" <<<"$out"
  grep -qx "local-path-provisioner https://github.com/rancher/local-path-provisioner.git $(pin local-path-provisioner) git-tags" <<<"$out"
}

@test "commit-pinned git entries resolve to a digest, not a tag" {
  out=$(matches cluster/values.yaml)
  grep -qx "gatekeeper-templates-psp https://github.com/open-policy-agent/gatekeeper-library.git $(pin gatekeeper-templates-psp) git-refs" <<<"$out"
}

@test "image tags pinned in chart values resolve to their image" {
  out=$(matches cluster/values.yaml)
  image=velero/velero-plugin-for-aws
  grep -qxE "$image $image v?[0-9]+\.[0-9]+\.[0-9]+ docker" <<<"$out"
}

@test "the Grafana plugin pin resolves to its GitHub releases" {
  run matches cluster/values.yaml
  [[ "$output" =~ VictoriaMetrics/victorialogs-datasource\ [^[:space:]]+\ [0-9]+\.[0-9]+\.[0-9]+\ github-releases ]]
}

@test "the CRD catalog tag is pinned and matched" {
  run matches tests/tool-versions.env
  [[ "$output" =~ CustomResourceDefinition/catalog\ v[0-9]+\.[0-9]+\.[0-9]+\ github-tags ]]
}

@test "the e2e storage driver is matched, and doesn't merge itself since CI never runs it" {
  run matches tests/tool-versions.env
  [[ "$output" =~ kubernetes-csi/csi-driver-host-path\ v[0-9]+\.[0-9]+\.[0-9]+\ github-tags ]]
  node -e '
    const cfg = eval("(" + require("fs").readFileSync(".github/renovate.json5", "utf8") + ")");
    const rule = cfg.packageRules.find(r => (r.matchFileNames || []).includes("tests/tool-versions.env"));
    if ((rule.matchDepNames || []).join() !== "CustomResourceDefinition/catalog") process.exit(1);'
}

@test "CI's prek version matches mise.toml and Renovate bumps both together" {
  want=$(yq -p toml -oy '.tools.prek' mise.toml)
  [ -n "$want" ]
  [ "$(grep -c "prek-version: $want" .github/workflows/ci.yaml)" = 2 ]
  run matches .github/workflows/ci.yaml
  [[ "$output" == *"j178/prek j178/prek $want github-releases"* ]]
  node -e '
    const cfg = eval("(" + require("fs").readFileSync(".github/renovate.json5", "utf8") + ")");
    const rule = (cfg.packageRules || []).find(r => r.groupName === "prek");
    if (!rule || !["prek", "j178/prek"].every(n => rule.matchPackageNames.includes(n))) process.exit(1);'
}

@test "Renovate reads the pins in tests/, which its preset would skip" {
  node -e '
    const cfg = eval("(" + require("fs").readFileSync(".github/renovate.json5", "utf8") + ")");
    const paths = cfg.ignorePaths || [];
    // Unset, the config:base preset ignores tests/ and with it tests/tool-versions.env.
    if (!paths.length || paths.some(p => p.includes("tests"))) process.exit(1);'
}

@test "tooling bumps merge themselves, but only after every check passes" {
  node -e '
    const cfg = eval("(" + require("fs").readFileSync(".github/renovate.json5", "utf8") + ")");
    const auto = cfg.packageRules.filter(r => r.automerge);
    const covers = (key, v) => auto.some(r => (r[key] || []).includes(v));
    if (!["mise", "pre-commit", "github-actions"].every(m => covers("matchManagers", m))) process.exit(1);
    if (!covers("matchFileNames", "tests/tool-versions.env")) process.exit(1);
    // CI runs on pull requests only, so a branch automerge would have no checks to wait for.
    if (auto.some(r => r.ignoreTests || r.platformAutomerge !== false || r.automergeType === "branch")) process.exit(1);
    // A grouped PR merges itself only when every update in it does; prek spans mise.toml and ci.yaml.
    if (cfg.packageRules.find(r => r.groupName === "prek").automerge !== true) process.exit(1);'
}

@test "GitHub Actions merge themselves for every update type, majors included, like mise.toml" {
  node -e '
    const cfg = eval("(" + require("fs").readFileSync(".github/renovate.json5", "utf8") + ")");
    const rule = cfg.packageRules.find(r => r.automerge && (r.matchManagers || []).includes("github-actions"));
    if (!rule || rule.matchUpdateTypes || cfg.minimumReleaseAge !== "7 days") process.exit(1);'
}

# What Renovate would do with an update to a catalog pin: "<merge|wait> <commit type>". Later rules win, as in Renovate.
decide() { # depName currentVersion updateType [depType]
  node -e '
    const cfg = eval("(" + require("fs").readFileSync(".github/renovate.json5", "utf8") + ")");
    const [name, version, update, type] = process.argv.slice(1);
    const known = ["description", "matchManagers", "matchFileNames", "matchDepNames", "matchPackageNames", "matchDepTypes", "matchUpdateTypes", "matchCurrentVersion"];
    const re = (p, v) => p[0] === "!" ? !new RegExp(p.slice(2, -1)).test(v) : new RegExp(p.slice(1, -1)).test(v);
    let out = { automerge: cfg.automerge || false, semanticCommitType: "chore" };
    for (const r of cfg.packageRules) {
      const odd = Object.keys(r).filter(k => k.startsWith("match") && !known.includes(k));
      if (odd.length) throw new Error("teach decide about " + odd);
      const is = (k, v) => !r[k] || r[k].includes(v);
      if (is("matchManagers", "custom.regex") && is("matchFileNames", "cluster/values.yaml") && is("matchDepNames", name) && is("matchPackageNames", name)
        && is("matchDepTypes", type) && is("matchUpdateTypes", update) && (!r.matchCurrentVersion || re(r.matchCurrentVersion, version))) out = { ...out, ...r };
    }
    console.log(out.automerge ? "merge" : "wait", out.semanticCommitType);' "$1" "$2" "$3" "${4-chart}"
}

@test "chart minor and patch updates merge themselves, without publishing a release" {
  [ "$(decide falco 9.2.0 patch)" = "merge chore" ]
  [ "$(decide falco 9.2.0 minor)" = "merge chore" ]
  [ "$(decide cert-manager v1.21.2 minor)" = "merge chore" ]
  [ "$(decide victoria-logs-single 0.13.15 patch)" = "merge chore" ]
  [ "$(decide cilium 1.20.2 patch)" = "merge chore" ]
}

@test "catalog updates that may change behavior wait for a person, and publish a release" {
  while read -r args; do
    # shellcheck disable=SC2086 # one word per argument
    [ "$(decide $args)" = "wait fix" ] || {
      echo "$args: $(decide $args)"
      return 1
    }
  done <<'UPDATES'
falco 9.2.0 major
victoria-logs-single 0.13.15 minor
opentelemetry-operator 0.124.1 major
local-path-provisioner v0.0.39 patch
cilium 1.20.2 minor
argo-cd 10.10.2 minor
longhorn 1.13.0 minor
gateway-helm 1.10.1 minor
velero 12.2.6 patch
velero/velero-plugin-for-aws v1.14.0 patch image
gatekeeper-templates-psp f8e3b4e9ab3b7d1a28092da75c2c5e71aedfd4b9 digest commit
UPDATES
}

@test "the charts held back by name are in the catalog, so a renamed one can't slip through" {
  names=$(node -e '
    const cfg = eval("(" + require("fs").readFileSync(".github/renovate.json5", "utf8") + ")");
    for (const r of cfg.packageRules) if (r.automerge === false) console.log((r.matchDepNames || []).join("\n"));')
  [ -n "$names" ]
  pins=$(matches cluster/values.yaml | cut -d' ' -f1)
  for name in $names; do grep -qxF "$name" <<<"$pins"; done
}

@test "only chart pins count as charts" {
  node -e '
    const cfg = eval("(" + require("fs").readFileSync(".github/renovate.json5", "utf8") + ")");
    for (const m of cfg.customManagers) {
      const chart = m.managerFilePatterns.some(p => p.includes("cluster")) && /charts/i.test(m.description) && !/commit/.test(m.description);
      if ((m.depTypeTemplate === "chart") !== chart) { console.log(m.description); process.exit(1); }
    }'
}

@test "nothing but Renovate merges pull requests" {
  ! grep -rqiE 'automerge|auto-approve|gh pr merge' .github/workflows
}

@test "the check for breaking app updates stops Renovate, but not a person" {
  job=$(yq -o json '.jobs[] | select(.name == "Chart app versions")' .github/workflows/ci.yaml)
  [ -n "$job" ]
  grep -q 'scripts/check-chart-apps' <<<"$job"
  [ "$(yq '.jobs.lint-test.needs | contains(["chart-apps"])' .github/workflows/ci.yaml)" = false ]
}

@test "Renovate leaves Helm and Kustomize to Argo CD, and kubectl on the cluster's minor version" {
  node -e '
    const cfg = eval("(" + require("fs").readFileSync(".github/renovate.json5", "utf8") + ")");
    const off = n => cfg.packageRules.find(r => r.enabled === false && (r.matchDepNames || []).includes(n));
    if (!off("helm") || !off("kustomize") || off("helm").matchUpdateTypes) process.exit(1);
    if (["major", "minor"].some(t => !off("kubectl")?.matchUpdateTypes?.includes(t))) process.exit(1);'
}

@test "charts that only work at matching versions update in one PR" {
  groups=$(node -e '
    const cfg = eval("(" + require("fs").readFileSync(".github/renovate.json5", "utf8") + ")");
    for (const r of cfg.packageRules) if (r.groupName) console.log(r.groupName, (r.matchDepNames || []).join(" "));')
  grep -qx 'velero velero velero/velero-plugin-for-aws' <<<"$groups"
}

@test "OpenEverest, its provider, and the operator update together, and never merge themselves" {
  node -e '
    const cfg = eval("(" + require("fs").readFileSync(".github/renovate.json5", "utf8") + ")");
    // Later rules win, so the last one that sets automerge for each chart decides.
    for (const name of ["openeverest", "provider-cloudnative-pg", "cloudnative-pg"]) {
      const rules = cfg.packageRules.filter(r => (r.matchDepNames || []).includes(name));
      const last = rules.at(-1);
      if (!last || last.automerge !== false || last.groupName !== "openeverest") process.exit(1);
      if (cfg.packageRules.indexOf(last) < cfg.packageRules.findLastIndex(r => r.automerge && (r.matchDepTypes || []).includes("chart"))) process.exit(1);
    }'
}
