# Design

The normative definition lives in the yass specs; start at `root.yass.yaml` or run
`yass list`. This doc holds what the specs can't: the shape at a glance, and why.

## Overview

A fresh cluster plus `clusters/<name>.yaml` goes through three layers, each gated on the
previous one being Synced and Healthy in Argo CD. With `valuesRepo`, a `config` Application also syncs the
rest of the cluster's folder:

| Layer     | Installed by                   | Purpose                                 | Spec                  |
| --------- | ------------------------------ | --------------------------------------- | --------------------- |
| bootstrap | `helm install` (once)          | CNI, Argo CD, Connect secrets           | `docs/spec/bootstrap` |
| core      | Argo CD, AppProject `core`     | Cluster works, is secure and observable | `docs/spec/core`      |
| platform  | Argo CD, AppProject `platform` | What applications consume               | `docs/spec/platform`  |
| config    | Argo CD, AppProject `config`   | The owner's folder: add-on Secrets      | `docs/spec/bootstrap` |

Providers: `eks`, `baremetal` (Talos), and `doks` (DigitalOcean). The project list, with chart, namespace, layer,
providers, and sync wave, is the `Catalog` design block in `root.yass.yaml`.

## Layer boundaries

**Core** is what every cluster needs to function, be secure, and be observable, whether
or not any application runs on it: networking, DNS, certificates, storage, node
autoscaling, admission policy, runtime security, secrets delivery, and metrics.
**Platform** is what applications consume: operators and tools that act on application
workloads or that teams opt into, such as Kafka, databases, VMs, migrations, promotion,
load testing, and autoscaling on app events.

Being in core doesn't make a component always installed. Only what the cluster, or the delivery of the other
components, fails without is (ADR 90).

Rule of thumb: if removing it breaks the cluster or an invariant other components rely on,
such as the default StorageClass, it's core. If removing it only takes away a capability
apps could use, it's platform.

How the boundary is enforced:

- **Ordering.** The platform layer doesn't start until every core Application is Synced
  and Healthy. Core's guarantees (all Healthy, exactly one default StorageClass, wave 1
  CRDs and webhooks established) are the platform layer's input, and it doesn't re-check
  them (`Core::RETURN` → `Platform::INPUT`).
- **Permissions.** AppProject `core` may create any cluster-scoped resource. AppProject
  `platform` is limited to CRDs, ClusterRoles, ClusterRoleBindings, webhook
  configurations, Namespaces, IngressClasses, and the few other kinds in `platformClusterKinds`. Each project
  also lists the namespaces of components the cluster doesn't install, because Argo CD can't clean up in a namespace
  its project doesn't list.
- **No platform components.** The platform layer installs only what `components` lists, so it can be empty. Its
  root Application stays, which is how Argo CD uninstalls the last component. See ADR 94.

## Optional components

Optionality works the same way in every layer. A catalog entry is either required, and always
installed, or opt-in, and installed only when `clusters/<name>.yaml` lists it under `components`.
Nothing opt-in is on by default, so that map plus the required entries is what the cluster runs. See
ADRs 83 and 90.

A few opt-in entries also come with the ones that need them: `kube-state-metrics` with a metrics stack,
`opentelemetry-operator` with any telemetry backend, `snapshot-controller` with `velero` or a storage driver
that takes snapshots, and `cloudnative-pg` with `openeverest`.

Everything installed carries `tier`, `category`, `provisioner`, and `repo` labels, plus any the cluster or a component
sets. A catalog entry's `labelValues` names the chart values that take them. See ADR 100.

An entry in `components` can also set the component's chart `version`, its `monitor`, its own settings, and any
chart `values`. Required components can be listed too, to change them. The cluster's `values` are merged last, so
they can undo a default this project relies on, such as a security setting. Charts published in one release share the
version set on the main one, and take their own `values`. See ADR 87.

[The component catalog](catalog.md) lists every entry and what installs it.

An unknown name is rejected, and so is a required one with nothing to change. A name the provider doesn't offer, such as
`kubevirt` on EKS, is accepted and does nothing.

- **CNI.** EKS and bare metal need exactly one: list `cilium`, or set `externalCni: true` and install your own
  before bootstrap. Your own then also has to route Services, and replaces what Cilium does here: LoadBalancer
  addresses on bare metal, network policies, and encryption between nodes. Don't switch a running cluster from one
  to the other; its network goes down. DigitalOcean manages the CNI on DOKS. See ADR 91.
- **Ingress.** `envoy-gateway` runs the Gateway API and is the only owner of its CRDs. After you remove
  it, Gateways and routes stay on the cluster, but nothing serves changes to them, and external-dns deletes their
  DNS records.
- **Policy.** `gatekeeper` brings the gatekeeper-library templates and six rules that report and never block.
- **Node autoscaling (EKS).** `karpenter` adds nodes once you create a NodePool. After you remove
  it, NodePools and nodes stay, but nothing adds, replaces, or removes nodes.
- **Storage.** Bare metal needs exactly one default storage, and anything else is rejected.
  `longhorn` is replicated. `local-path-provisioner` is node-local, with no replication. `rook` runs
  Rook Ceph (block pool only, three-way replicated, over every unused node device). To bring your own,
  enable none of them and set `defaultStorageClass`; bootstrap checks that it exists and is the only
  default. Either way, core guarantees exactly one default StorageClass to the platform layer.
- **Extra storage (bare metal).** `csi-driver-nfs` with `server` and `share`
  adds a non-default `nfs-csi` StorageClass. `democratic-csi` adds a non-default
  `iscsi` StorageClass against TrueNAS, a ZFS host, or Synology; its `driver` names the
  driver, and the Secret `democratic-csi-driver-config` holds its whole config. `truenas-csi`, TrueNAS's own driver, adds a non-default
  `truenas-iscsi` StorageClass on TrueNAS 25.10 or newer; it takes the API's `url` and a `pool`, and reads the API key from the
  Secret `truenas-csi`. It checks the certificate: give TrueNAS one issued for the host in `url`, with `values.truenas.caBundle` for a private CA, or set `values.truenas.insecureSkipTLS`. The one TrueNAS ships with is only for `localhost`. Both iSCSI drivers need the
  Talos `iscsi-tools` extension. See ADR 101.
- **Volume snapshots.** `snapshot-controller` owns the snapshot CRDs, which stay if you remove it. Only `velero` installs a VolumeSnapshotClass; otherwise add one for the driver in use.
  local-path-provisioner volumes can't be snapshotted. See ADR 72.
- **Backups.** `velero` with `bucket` and `region` backs up cluster objects
  and volume data to an S3-compatible bucket; `s3Url` points it at a store other than AWS S3.
  Nothing is backed up until you set `schedule` or create a Backup. Secrets in the bucket
  aren't encrypted by Velero, so restrict and encrypt the bucket. See ADR 74.
- **Identity.** `authentik`, `keycloak`, and `oauth2-proxy` are opt-in platform add-ons.
  Authentik and Keycloak use an external Postgres (`postgresHost`); oauth2-proxy signs
  in through `issuerUrl`. Secrets come from 1Password. None is exposed or configured
  beyond install; add routes, realms, and clients per cluster.
- **Metrics.** `kube-prometheus-stack` or `victoria-metrics-k8s-stack`
  (never both) installs a full metrics stack in `monitoring`, with the prometheus-operator CRDs
  and kube-state-metrics. `grafana` adds Grafana with a
  datasource for whichever stack is on; its admin password comes from 1Password. See ADRs 65-66.
  With a stack on, core infrastructure (Cilium, Argo CD, cert-manager, external-secrets, storage,
  DNS, Karpenter, runtime inspection, kube-state-metrics) gets ServiceMonitors by default;
  `monitor: true` or `monitor: false` in a component's entry changes that per cluster. See ADR 68.
- **Node faults.** `node-problem-detector` reads each node's kernel log and reports faults, such as hung tasks,
  out-of-memory kills, and read-only filesystems, as node conditions and events. It fixes nothing. With a metrics
  stack on, it also raises alerts for most of them. See ADR 92.
- **Logs and traces.** `victoria-logs` collects every container's logs, and
  `victoria-traces` stores OpenTelemetry traces. Each works with either
  metrics stack or none. Grafana gets a datasource for each, and links them when both are on. See
  ADR 75.
- **Telemetry from applications.** With any metrics, logs, or traces backend on, the OpenTelemetry
  operator runs a cluster collector and a shared Instrumentation. Applications plug in with one
  annotation or one address, whatever the backend. See [Send telemetry from your
  application](send-telemetry.md) and ADR 78.
- **Resource recommendations.** `vertical-pod-autoscaler` changes nothing until a workload
  has a VerticalPodAutoscaler. Start with `updateMode: "Off"`, and don't combine it with KEDA on CPU
  or memory. See ADR 76.
- **CI runners.** `arc` with `githubConfigUrl` installs Actions Runner Controller
  and one runner scale set named after the cluster (`runs-on: <clusterName>`), registered with a
  GitHub App from 1Password, in Kubernetes container mode, up to `maxRunners` (default 5).
  Workflows that need a Docker daemon don't work there. See ADR 67.
- **Secrets manager.** `openbao` with the `openbao-seal` Secret runs OpenBao as a
  three-replica Raft cluster that unseals itself with a static key from 1Password and
  self-initializes with only Kubernetes auth: get in with a token for the `openbao-admin`
  ServiceAccount and role `admin`. Apps read it through external-secrets. See ADR 69.
- **Tailnet access.** `tailscale-operator` with the `operator-oauth` Secret
  installs the Tailscale operator as `<clusterName>-tailscale-operator`; expose a workload with an
  Ingress of class `tailscale`. No API server proxy or Connector by default. See ADR 70.
- **Chaos experiments.** `chaos-mesh` installs Chaos Mesh with its dashboard (token
  auth, no route) and DNS chaos server. Experiments only affect namespaces annotated
  `chaos-mesh.org/inject=enabled`, so core is out of reach unless annotated on purpose. See ADR 71.
- **Runtime inspection.** Falco and Tetragon are opt-in on every provider; neither is
  installed unless listed in `components`.
- **Pull-through cache.** `zot` with `ip` (an address in
  cilium's `lbIpPool`) runs zot as an on-demand mirror of Docker Hub, ghcr.io, quay.io,
  registry.k8s.io, public.ecr.aws, and gcr.io. `scripts/talos-registry-patch` renders the
  Talos mirror config that points nodes at it; Talos falls back to upstream if zot is down.
  On EKS, use an ECR pull-through cache configured outside the cluster instead.
- **DNS records.** `external-dns` manages the zones in its `values.domainFilters`, which it requires: without them it
  would manage every zone its token reaches. It makes records for Services and Ingresses. With
  `envoy-gateway` enabled it also covers the hostnames of HTTPRoutes, GRPCRoutes, and TLSRoutes. On DigitalOcean
  routes get no records, because only some clusters there have the Gateway API CRDs.
- **Where a setting goes.** Top-level keys describe the cluster or how it's set up. A setting only one component uses
  goes in that component's entry. The catalog's `requiredValues` names the ones a cluster can't leave out. See ADR 96.
- **Knock-on effects.** `kargo` needs its `kargo-admin` Secret from the config folder. `cdi` needs
  `kubevirt` enabled too, and `kubevirt` can run without `cdi`.
- **PostgreSQL.** `cloudnative-pg` installs only the operator, and you write the databases as manifests. `openeverest`
  adds an API and web UI on top. It's an alpha, so don't keep data in it that you can't lose. Turning either one off
  keeps the databases running, but nothing repairs them until it's back on. No database is backed up until you set that up.
  Before you turn `openeverest` off, delete its `BackupStorage` and `MonitoringDestination` objects. Argo CD
  can't finish removing it while they're in use.
- **Provider scope is not optionality.** Projects that exist only for one provider (Karpenter
  on EKS, Longhorn on bare metal) are set by the catalog's providers, not by `components`.

Changes are verified by render tests (helm template, kubeconform, conftest Rego), API
tests (server-side dry-run against kwok), and a risk check that compares the rendered base
and head trees. `scripts/verify-e2e` runs telemetry, backup, and VPA on a kind cluster, on
demand. See `docs/spec/verification`.

## Decisions

Decisions are recorded as ADRs in [`docs/adr/`](adr/), managed with
[adrs](https://github.com/joshrotenberg/adrs); see `AGENTS.md` for how to add one.

## Known gaps

- No object storage on bare metal, so backups there need an S3-compatible store outside the cluster.
- The e2e test covers telemetry, backup and restore, and VPA only, on demand (ADR 79). Other version
  upgrades are checked only by render, API, and risk tests.
- No restore has been tried on Longhorn, Rook Ceph, EBS, or DigitalOcean volumes.
- The risk check's Rego is unit-tested, but it hasn't yet run against a real risky base commit.
- KubeVirt and CDI come from a small community publisher; watch for lag behind upstream.
- Operator-created workloads (KubeVirt's virt-handler, database pods) aren't in any render, so only the dryrun Constraints see them.
- `argocd-initial-admin-secret` stays in the cluster until Argo CD SSO exists; deleting it now would lose admin access.
- Egress is unrestricted; tighten with Hubble data after audit mode.
- No test runs a cluster with `externalCni`; only its render and the bootstrap steps are checked.
- On doks there are no network policies and no WireGuard: DigitalOcean manages Cilium, so audit
  mode can't be turned on and policies would enforce immediately.
- argocd-agent's PKI (CA, server and client certificates, JWT key) is issued outside this project
  and stored in 1Password; whether the principal also needs the CA's private key is unverified
  until e2e.
- EKS paths, Longhorn, and KubeVirt can't be exercised locally.

## Planned

- **E2E on Talos.** Spin up Talos in Docker (`talosctl cluster create`) in CI, run
  bootstrap, core, and platform for the baremetal provider, and assert every Application
  reaches Synced and Healthy. Run it nightly, and on pull requests that change e2e-relevant
  paths, such as pins, bootstrap, or the cluster/ chart. Its main job is to catch version
  updates that break the stack. Expect Longhorn and KubeVirt to need host support or test
  overrides there; it gets specified once the approach is proven.
- **DOKS in e2e.** A disposable DOKS cluster per run is a cheap real-cloud e2e target for the
  `doks` provider, alongside the Talos-in-Docker run.
- **Rego for in-cluster behavior.** Reuse the conftest policies, or Gatekeeper
  constraints, to assert behavior on a running cluster as part of e2e.
