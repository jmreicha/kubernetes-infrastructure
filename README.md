# Kubernetes Infrastructure

This project turns a fresh Kubernetes cluster into a working one: networking, GitOps, certificates, secrets, and
storage. It also offers optional components that many clusters need, such as monitoring, backups, ingress, and
policy. It runs on EKS, bare metal (Talos), and DigitalOcean (DOKS), and Argo CD delivers it.

## What it's responsible for

| The platform                                                     | You                                                             |
| ---------------------------------------------------------------- | --------------------------------------------------------------- |
| Installs the few components every cluster needs                  | Create the cluster, its nodes, and its cloud permissions        |
| Offers optional components, each off until your values file asks | Choose them, one values file per cluster                        |
| Pins, tests, and updates the version of each                     | Choose when to upgrade, with `gitRevision`                      |
| Installs operators and controllers                               | Create what they act on: routes, issuers, databases, dashboards |
| Defines the name and keys of each Secret a component reads       | Keep the Secrets in 1Password                                   |

It doesn't run your applications. Those belong in their own repos, and this one shouldn't know about them.

**Always installed:** Argo CD, cert-manager, External Secrets, 1Password Connect, and metrics-server, plus the EBS CSI
driver and AWS Load Balancer Controller on EKS. You also choose a CNI (Cilium or your own), and default storage on
bare metal. Everything else is opt-in; [the component catalog](docs/catalog.md) lists it.

**Before adding a component,** check that it passes all three:

1. It serves the cluster or many of its applications, not one application.
2. A cluster that wants it would otherwise have to install and update it by itself.
3. Someone will run it. Unused components still cost updates, tests, and specs.

Make it opt-in, unless the cluster or the delivery of the other components fails without it. See ADR 90.

## How it works

![The platform team edits one cluster file; Argo CD reads the repo and installs the core layer, then the platform layer](docs/diagrams/platform-overview.drawio.svg)

A cluster comes up in three layers, each waiting for the one before it to be Synced and Healthy:

| Layer     | What                                                                                         | Installed by                      |
| --------- | -------------------------------------------------------------------------------------------- | --------------------------------- |
| bootstrap | Cilium, unless you bring your own CNI, Argo CD, and the Prometheus CRDs with a metrics stack | `scripts/bootstrap-cluster`, once |
| core      | What the cluster itself uses: DNS, certs, storage, policy, etc.                              | Argo CD, AppProject `core`        |
| platform  | What applications use: Kafka, databases, VMs, Kargo, etc.                                    | Argo CD, AppProject `platform`    |

- **`cluster/`** is a Helm chart. `cluster/values.yaml` is the catalog: every project with its chart,
  pinned version, namespace, layer, providers, and sync wave. The chart turns the catalog plus a
  cluster's values into Argo CD Applications.
- **`clusters/<name>.yaml`** holds the only per-cluster settings: provider (`eks`,
  `baremetal`, or `doks`), `components` with their settings, and `op://` references for secrets.
  It's a Helm values file layered over `cluster/values.yaml` (`helm template cluster/ -f clusters/<name>.yaml`).
  Argo CD renders it from git, so merging a change to it updates the cluster. See `examples/`.
- **`scripts/bootstrap-cluster`** installs Cilium (unless the cluster brings its own CNI) and Argo CD, seeds the 1Password Connect secrets, and applies a single
  `cluster` root Application. From then on Argo CD manages everything, including itself.
- **Renovate** keeps versions current (after 7 days of stability), and CI checks every change. It merges
  tooling updates, and the minor and patch chart updates that shouldn't change behavior, once every check
  passes. Any other catalog update waits for you as a `fix(deps)` pull request, which publishes a release when
  you merge it. ADR 88 lists which ones wait.

The specs in [`root.yass.yaml`](root.yass.yaml) and [`docs/spec/`](docs/spec/) are the contract the code
is built against; [`docs/design.md`](docs/design.md) explains the design, [`docs/catalog.md`](docs/catalog.md) lists every component and how to turn it on, [`docs/send-telemetry.md`](docs/send-telemetry.md) shows application teams how to plug in, and [`docs/adr/`](docs/adr/) records the decisions behind it.

## What applications get

Application teams add a resource to their own namespace, and the platform runs what's behind it:

![What an application adds, which components act on it, and what the application gets, for telemetry, secrets, storage, traffic, scaling, Kafka, databases, and VMs](docs/diagrams/platform-app-view.drawio.svg)

Both diagrams are pages of [`platform-overview.drawio`](docs/diagrams/platform-overview.drawio). Edit that file,
then export each page again:

```bash
drawio --export --embed-diagram --optimize-svg --format svg --border 10 --page-index 1 --output docs/diagrams/platform-overview.drawio.svg docs/diagrams/platform-overview.drawio
drawio --export --embed-diagram --optimize-svg --format svg --border 10 --page-index 2 --output docs/diagrams/platform-app-view.drawio.svg docs/diagrams/platform-overview.drawio
```

## Layout

| Path                           | What                                                                                           |
| ------------------------------ | ---------------------------------------------------------------------------------------------- |
| `cluster/`                     | App-of-apps chart; `values.yaml` is the catalog, `values.schema.json` its shape                |
| `clusters/`                    | One values file per cluster ([`docs/spec/values`](docs/spec/values.yass.yaml))                 |
| `examples/`                    | Example cluster values to copy from; also the test fixtures, so they stay valid                |
| `scripts/`                     | Every entry point: `bootstrap`, `test`, `cibuild`, `bootstrap-cluster`, and the tools they use |
| `policies/`                    | Rego for cluster values, render rules, and risky-change checks, with tests                     |
| `tests/`                       | Chart tests (`tests/chart/`), bats tests, and stubs                                            |
| `root.yass.yaml`, `docs/spec/` | The specs                                                                                      |
| `archive/`                     | The previous layout, kept for reference; not deployed or tested                                |

## Setup

Everything runs through [mise](https://mise.jdx.dev), which installs every other tool at the
version pinned in `mise.toml` (Helm, kubectl, yq, conftest, prek, talosctl, and the rest). Install
mise first, then install the tools and git hooks:

```bash
scripts/bootstrap
```

## Bring up a cluster

1. Start from a fresh cluster. On Talos, disable kube-proxy and flannel in the machine config. To run a CNI other
   than Cilium, install it now, keep kube-proxy unless it replaces it, and set `externalCni: true` in step 2.
2. Copy the closest example to `clusters/<name>.yaml`, then set `clusterName` to `<name>` and
   replace the addresses and `op://` references (secrets are references, never values):

   | Example                    | What it shows                                                                 |
   | -------------------------- | ----------------------------------------------------------------------------- |
   | `<provider>-minimal.yaml`  | The smallest valid file for `eks`, `baremetal`, or `doks`                     |
   | `<provider>-complete.yaml` | Every setting and component the provider supports, to copy what you need from |
   | `baremetal-rook.yaml`      | The minimal bare metal file, with Rook Ceph as the default storage            |

   ```bash
   cp examples/<provider>-minimal.yaml clusters/<name>.yaml
   ```

3. Point kubectl at the cluster, sign in to the [1Password CLI](https://developer.1password.com/docs/cli/)
   (`op`, installed separately so it works with the 1Password app), and run:

   ```bash
   scripts/bootstrap-cluster clusters/<name>.yaml
   ```

   It validates the values, installs Cilium and Argo CD, seeds the 1Password Connect secrets, hands over to Argo CD,
   then waits up to 30 minutes per layer and names any Application that isn't healthy
   (`--no-wait` returns after handover). It's safe to re-run.

**Values and config in another repo:** keep each cluster in a folder of its own repo, with its
values as `values.yaml` or `platform.yaml` (one, not both: the `config` Application syncs the
other as a manifest), and add `valuesRepo` to it. Argo CD then reads the chart from here and
the values from there, and the `config` Application syncs every other manifest in that folder:
the ClusterSecretStore and ExternalSecrets that supply add-on Secrets (see `examples/config/`),
and anything else the cluster needs. For a private repo, add `secretRefs.valuesRepoToken`, a
read-only token that bootstrap seeds as Argo CD repository credentials:

```yaml
valuesRepo:
  url: https://github.com/<owner>/infra-live.git
  path: kubernetes/<name>/values.yaml # must end in /<clusterName>/values.yaml or /<clusterName>/platform.yaml
  revision: main
secretRefs:
  valuesRepoToken: op://${OP_VAULT}/<name>-argocd/token # one per cluster, so each can be revoked alone
```

Pin the platform with `gitRevision: vX.Y.Z` (a release tag) in that file, and bootstrap
without a checkout of this repo. The script fetches its own tree at that tag, the same revision
Argo CD then tracks:

```bash
curl -fsSL https://raw.githubusercontent.com/jmreicha/kubernetes-platform/vX.Y.Z/scripts/bootstrap-cluster \
  | bash -s -- kubernetes/<name>/values.yaml
```

**Add-on secrets:** bootstrap seeds only the 1Password Connect credentials and token (and the
values-repo token). Every add-on Secret, such as Cloudflare's token or Grafana's admin password,
comes from an ExternalSecret in the cluster's config folder. `examples/config/` has the
ClusterSecretStore and one ExternalSecret per add-on, with the name, namespace, and keys it reads.

**Vault per environment:** write a reference's vault as `${OP_VAULT}`
(`op://${OP_VAULT}/<item>/<field>`) and set `OP_VAULT` when you run bootstrap.

**Talos installing Cilium itself:** run `scripts/talos-cilium-patch clusters/<name>.yaml`
and apply the patch to the machine config; bootstrap then skips Cilium and Argo CD adopts it.
Remove the inline manifest afterwards so `talosctl upgrade-k8s` can't roll back later upgrades.

## Common changes

- **Turn components on or off** per cluster, the same way in every layer: list them under `components`.
  Nothing beyond the required components is on by default. Removing an entry uninstalls the component.
- **Change a component on one cluster**, required ones included, in its entry:

  ```yaml
  components:
    keda:
      version: <chart version> # exact; without it, the catalog's version runs
      monitor: true # needs a metrics stack
      values: # anything the chart accepts, merged over this project's values
        operator:
          replicaCount: 2
  ```

  The cluster's `values` win, and a list replaces the whole list. CI here checks only the catalog's versions and
  values, so check your own. Never put a secret in `values`; reference a Secret from the config folder.

- **Storage (bare metal):** list exactly one of `longhorn`, `rook`, or `local-path-provisioner`, or
  set `defaultStorageClass` to your own. `csi-driver-nfs` and `democratic-csi` add NFS and
  iSCSI StorageClasses next to the default one.
- **Upgrading from v0.10:** settings that only one component uses moved into its `components` entry. The new chart
  rejects the old keys, and names what to write for each:

  | Old key                          | Now                                                                                            |
  | -------------------------------- | ---------------------------------------------------------------------------------------------- |
  | `apiServerHost`, `apiServerPort` | `components.cilium.values`, as `k8sServiceHost` and `k8sServicePort`. Talos can leave both out |
  | `lbIpPool`                       | `components.cilium.lbIpPool`                                                                   |
  | `region`, `vpcId`                | `components.aws-load-balancer-controller.values`                                               |
  | `domain`                         | List `external-dns`, with the zone in `values.domainFilters`                                   |
  | `kubernetesVersion`              | Remove it. Nothing on the cluster read it                                                      |
  | `coreOnly`                       | Remove it. It hid any platform component you listed, so first take out the ones you don't want |

  `kubechecks` is gone too. Take it out of `components`, and its ExternalSecret out of the config folder. Argo CD
  uninstalls it.

  For a cluster pinned to a release with its values in another repo (`valuesRepo`), go in this order. The old chart
  reads the file too, and without the old keys it would take away Cilium's API server address and your LoadBalancer
  addresses:
  1. Change your copy of the file, with a higher `gitRevision`, and rerun bootstrap with `--no-wait` before you push.
     That moves the `cluster` root, which reports an error and changes nothing until the next step.
  2. Commit and push. external-dns may be reinstalled along the way, and its records stay.

  The other two setups differ:
  - **`valuesRepo` without `gitRevision`:** the cluster tracks `main`. Change the file after `main` moves. Until then
    the cluster reports an error and changes nothing.
  - **Values file in this repo:** change it in the commit that brings the new release.

- **Going back to v0.10:** the old chart ignores the settings that moved, so Cilium would lose its API server address.
  Restore the file from before the upgrade, lower `gitRevision` in the same commit, and push it. Only then rerun
  bootstrap with `--no-wait`.
- **Upgrading from v0.9:** fewer components are always installed, and Argo CD uninstalls any you don't list. Go to v0.10.1
  first, and then follow the steps from v0.10.
  1. Add the ones you use to `components`. Give these an empty `values`, which v0.9 accepts too. With only `{}`, v0.9
     fails to render, and so does going back to it:

     ```yaml
     components:
       cilium: # required on EKS and bare metal
         values: {}
       envoy-gateway:
         values: {}
     ```

     The others are `gatekeeper`, `karpenter`, `kor`, and, if you use them without a component that brings them,
     `kube-state-metrics`, `opentelemetry-operator`, and `snapshot-controller`.

  2. Remove `agentgateway`, `envoy-ai-gateway`, and `agent-sandbox`, which are gone. Delete their resources first,
     while their controllers still run.
  3. Raise `gitRevision` in the same commit, push it, and rerun bootstrap with `--no-wait`, which moves the `cluster`
     root. A cluster that tracks `main` has no `gitRevision`: do steps 1 and 2 before `main` moves.

  v0.9 and v0.10.0 leave a removed component running when nothing else installed uses its namespace.
  Every version leaves `agentgateway`, `envoy-ai-gateway`, and `agent-sandbox` running. If that happened, check what is
  in the component's namespace, then delete the namespace. Move your data off a storage component first.

  Argo CD keeps the CRDs of a component it uninstalls, and what you created with them, but nothing acts on those
  any more. Without `envoy-gateway`, external-dns also deletes the DNS records of your routes.

- **Upgrading from a release that had `enable` or `disable`:** every cluster has to do this. Go to v0.10.1 here
  too, before any later release.
  `components` replaces both, along with `monitor`, `pullThroughCacheIp`, and the settings blocks such as
  `velero`. The new chart names each old key and what to write instead.

  From a release that had `disable`, even one where you never set it, first list every
  formerly default component you run: `longhorn` or `local-path-provisioner`, `kubevirt`, `cdi`, `keda`, `k6-operator`, `strimzi`, `openeverest`,
  `atlas-operator`, `crossplane`, `reloader`, `argocd-image-updater`, `kargo`, and `kubechecks`. Argo CD
  uninstalls any you leave out, without an error if the file has no old keys.

  For a cluster pinned to a release with its values in another repo (`valuesRepo`), go in this
  order, because the old chart uninstalls whatever `enable` no longer lists:
  1. Commit and push a higher `gitRevision` and a full `components` map, and keep every old key. Wait until the
     `targetRevision` of `root-core` and `root-platform` is the new release. With the old keys still there they
     report an error and change nothing.
  2. Delete the old keys in your copy, and rerun bootstrap with `--no-wait` before you push. That moves the
     `cluster` root, which `gitRevision` alone never does.
  3. Commit and push the deletion.

  The other two setups differ:
  - **`valuesRepo` without `gitRevision`:** the cluster tracks `main`, so it upgrades when `main` does. Add
    `components` before then, and delete the old keys after. Skip the bootstrap rerun.
  - **Values file in this repo:** the chart and the values come from the same commit, so replace the old keys
    in one commit.

- **Going back to a release that had `enable`:** put the old keys back before you lower `gitRevision`. The old
  chart ignores `components`, so without them Argo CD uninstalls everything opt-in.

- **Identity:** list `authentik`, `keycloak`, or `oauth2-proxy`, with the settings shown
  in the complete examples and their Secrets from the config folder. Authentik and Keycloak need an external Postgres.
- **Argo CD agent:** `argocd-agent` with its `principalAddress` and `principalPort` reports a
  cluster's Argo CD to a hub; the hub lists `argocd-agent-principal`. Certificates come
  from the config folder.
- **Pull-through cache (bare metal):** list `zot` with its `ip`, then apply
  `scripts/talos-registry-patch clusters/<name>.yaml` to the Talos machine config.
- **Upgrade a project:** Renovate opens the PR. If `Chart app versions` fails on it, the chart carries a breaking
  app update: read the release notes, and change the title to `fix(deps)` when you merge. To do it by hand, bump `version` in
  `cluster/values.yaml`. To hold back or move one cluster, set `version` in its `components`.
- **Add a project:** add a catalog entry to `cluster/values.yaml` and to the `Catalog` in
  `root.yass.yaml`, add any per-project rules to the spec under `docs/spec/`, and update the expected
  Applications in `tests/chart/layers_test.yaml`.

## Testing

Everything runs through prek:

```bash
prek run --all-files                       # fast: format, lint, specs, Rego, chart, and bats tests
prek run --all-files --hook-stage manual   # render every fixture, kwok API dry-run (Docker), risk check
mise exec -- scripts/verify-e2e            # telemetry, backup, and VPA on a kind cluster (Docker)
```

Commits run the fast hooks. On a commit, the bats hook runs only the test files that the change can
reach (`scripts/bats-tests --list <files>` shows them), one per CPU. Set `BATS_JOBS` to use fewer CPUs.
CI (`.github/workflows/ci.yaml`) runs both, with each slow hook in its own job. The required check,
`Lint/Test`, passes only when every job does.

## Releases

Once `Lint/Test` passes on main, CI runs `scripts/release`. cocogitto reads the conventional commits
since the last tag: a `feat` bumps the minor version and a `fix` bumps the patch (pre-1.0, a breaking
change bumps the minor). It pushes only a `vX.Y.Z` tag, with no commit to the protected main, and
publishes a GitHub release with notes from the merged PRs. Consumers pin these tags.
