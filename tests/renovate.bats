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
  grep -qx "kargo ghcr.io/akuity/kargo-charts $(pin kargo) docker" <<<"$out"
  grep -qx "cilium https://helm.cilium.io $(pin cilium) helm" <<<"$out"
  grep -qx "local-path-provisioner https://github.com/rancher/local-path-provisioner.git $(pin local-path-provisioner) git-tags" <<<"$out"
}

@test "commit-pinned git entries resolve to a digest, not a tag" {
  out=$(matches cluster/values.yaml)
  grep -qx "gatekeeper-templates-psp https://github.com/open-policy-agent/gatekeeper-library.git $(pin gatekeeper-templates-psp) git-refs" <<<"$out"
}

@test "image tags pinned in chart values resolve to their image" {
  out=$(matches cluster/values.yaml)
  grep -qx 'yonahdissen/kor yonahdissen/kor v0.6.9 docker' <<<"$out"
  grep -qx 'ghcr.io/zapier/kubechecks ghcr.io/zapier/kubechecks v3.5.0 docker' <<<"$out"
  grep -qx 'ghcr.io/actions/actions-runner ghcr.io/actions/actions-runner 2.338.2 docker' <<<"$out"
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

@test "Renovate skips the archive, whose PRs would use up prConcurrentLimit, but not the pins in tests/" {
  node -e '
    const cfg = eval("(" + require("fs").readFileSync(".github/renovate.json5", "utf8") + ")");
    const paths = cfg.ignorePaths || [];
    // Unset, the config:base preset ignores tests/ and with it tests/tool-versions.env.
    if (!paths.includes("archive/**") || paths.some(p => p.includes("tests"))) process.exit(1);'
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

@test "catalog bumps never merge themselves, since Argo CD deploys them" {
  node -e '
    const cfg = eval("(" + require("fs").readFileSync(".github/renovate.json5", "utf8") + ")");
    if (cfg.automerge) process.exit(1);
    for (const r of cfg.packageRules.filter(r => r.automerge)) {
      if (![r.matchManagers, r.matchFileNames, r.matchPackageNames].some(m => m?.length)) process.exit(1);
      if ((r.matchManagers || []).some(m => m.includes("regex")) || (r.matchFileNames || []).some(f => f.includes("cluster"))) process.exit(1);
    }'
  # No CI job may merge pull requests either: it would not tell the catalog from the tools.
  ! grep -rqiE 'automerge|auto-approve|gh pr merge' .github/workflows
}

@test "Renovate leaves Helm and Kustomize to Argo CD, and kubectl on the cluster's minor version" {
  node -e '
    const cfg = eval("(" + require("fs").readFileSync(".github/renovate.json5", "utf8") + ")");
    const off = n => cfg.packageRules.find(r => r.enabled === false && (r.matchDepNames || []).includes(n));
    if (!off("helm") || !off("kustomize") || off("helm").matchUpdateTypes) process.exit(1);
    if (["major", "minor"].some(t => !off("kubectl")?.matchUpdateTypes?.includes(t))) process.exit(1);
    // The kubechecks token Job runs the kubectl image, which follows the same rule.
    const img = cfg.packageRules.find(r => r.enabled === false && (r.matchDepNames || []).includes("registry.k8s.io/kubectl"));
    if (["major", "minor"].some(t => !img?.matchUpdateTypes?.includes(t))) process.exit(1);'
}

@test "charts that only work at matching versions update in one PR" {
  groups=$(node -e '
    const cfg = eval("(" + require("fs").readFileSync(".github/renovate.json5", "utf8") + ")");
    for (const r of cfg.packageRules) if (r.groupName) console.log(r.groupName, (r.matchDepNames || []).join(" "));')
  grep -qx 'agentgateway agentgateway agentgateway-crds' <<<"$groups"
  grep -qx 'envoy-gateway gateway-helm ai-gateway-helm ai-gateway-crds-helm' <<<"$groups"
}
