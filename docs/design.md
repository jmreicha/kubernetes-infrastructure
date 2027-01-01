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
workloads or that teams opt into, such as databases, backups, and restarts when config changes.

The catalog holds only what every cluster needs or several clusters want. Anything else goes in the cluster's own
folder, and [Add-ons that left the catalog](add-ons.md) lists the ones this project used to offer. See ADR 102.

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
`opentelemetry-operator` with any telemetry backend, `snapshot-controller` with `velero` or `longhorn`, and `cloudnative-pg` with `openeverest`.

Everything installed carries `tier`, `category`, `provisioner`, and `repo` labels, plus any the cluster or a component
sets. A catalog entry's `labelValues` names the chart values that take them. See ADR 100.

An entry in `components` can also set the component's chart `version`, its `monitor`, its own settings, and any
chart `values`. Required components can be listed too, to change them. The cluster's `values` are merged last, so
they can undo a default this project relies on, such as a security setting. See ADR 87.

[The component catalog](catalog.md) lists every entry and what installs it.

An unknown name is rejected, and so is a required one with nothing to change. A name the provider doesn't offer, such as
`longhorn` on EKS, is accepted and does nothing.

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
  `longhorn` is replicated. `local-path-provisioner` is node-local, with no replication. To bring your own,
  enable neither and set `defaultStorageClass`; bootstrap checks that it exists and is the only
  default. Either way, core guarantees exactly one default StorageClass to the platform layer.
- **Volume snapshots.** `snapshot-controller` owns the snapshot CRDs, which stay if you remove it. Only `velero` installs a VolumeSnapshotClass; otherwise add one for the driver in use.
  local-path-provisioner volumes can't be snapshotted. See ADR 72.
- **Backups.** `velero` with `bucket` and `region` backs up cluster objects
  and volume data to an S3-compatible bucket; `s3Url` points it at a store other than AWS S3.
  Nothing is backed up until you set `schedule` or create a Backup. Secrets in the bucket
  aren't encrypted by Velero, so restrict and encrypt the bucket. See ADR 74.
- **Metrics.** `victoria-metrics-k8s-stack` installs a full metrics stack in `monitoring`, with the prometheus-operator CRDs
  and kube-state-metrics. `grafana` adds Grafana with a
  datasource for it; its admin password comes from 1Password. See ADRs 65-66.
  With a stack on, core infrastructure (Cilium, Argo CD, cert-manager, external-secrets, storage,
  DNS, Karpenter, runtime inspection, kube-state-metrics) gets ServiceMonitors by default;
  `monitor: true` or `monitor: false` in a component's entry changes that per cluster. See ADR 68.
- **Logs and traces.** `victoria-logs` collects every container's logs, and
  `victoria-traces` stores OpenTelemetry traces. Each works with or without
  the metrics stack. Grafana gets a datasource for each, and links them when both are on. See
  ADR 75.
- **Telemetry from applications.** With any metrics, logs, or traces backend on, the OpenTelemetry
  operator runs a cluster collector and a shared Instrumentation. Applications plug in with one
  annotation or one address, whatever the backend. See [Send telemetry from your
  application](send-telemetry.md) and ADR 78.
- **Runtime inspection.** Falco and Tetragon are opt-in on every provider; neither is
  installed unless listed in `components`.
- **DNS records.** `external-dns` manages the zones in its `values.domainFilters`, which it requires: without them it
  would manage every zone its token reaches. It makes records for Services and Ingresses. With
  `envoy-gateway` enabled it also covers the hostnames of HTTPRoutes, GRPCRoutes, and TLSRoutes. On DigitalOcean
  routes get no records, because only some clusters there have the Gateway API CRDs.
- **Where a setting goes.** Top-level keys describe the cluster or how it's set up. A setting only one component uses
  goes in that component's entry. The catalog's `requiredValues` names the ones a cluster can't leave out. See ADR 96.
- **PostgreSQL.** `cloudnative-pg` installs only the operator, and you write the databases as manifests. `openeverest`
  adds an API and web UI on top. Turning either one off keeps the databases running, but nothing repairs them until it's
  back on. No database is backed up until you set that up. Before you turn `openeverest` off, take the backup storage out
  of each `Instance`, then delete the `Backup`, `BackupStorage`, and `MonitoringDestination` objects, and wait until they're
  gone. Leftover backups never finish deleting without OpenEverest. It refuses to be removed while storage, monitoring
  destinations, or their Secrets are in use, and the log of its `openeverest-controller-uninstall-check` Job lists them.
- **Provider scope is not optionality.** Projects that exist only for one provider (Karpenter
  on EKS, Longhorn on bare metal) are set by the catalog's providers, not by `components`.

Changes are verified by render tests (helm template, kubeconform, conftest Rego), API
tests (server-side dry-run against kwok), and a risk check that compares the rendered base
and head trees. `scripts/verify-e2e` runs telemetry and backup on a kind cluster, on
demand. See `docs/spec/verification`.

## Decisions

Decisions are recorded as ADRs in [`docs/adr/`](adr/), managed with
[adrs](https://github.com/joshrotenberg/adrs); see `AGENTS.md` for how to add one.

## Known gaps

- No object storage on bare metal, so backups there need an S3-compatible store outside the cluster.
- The e2e test covers only telemetry, backup, and restore, on demand (ADR 79). Other version
  upgrades are checked only by render, API, and risk tests.
- No restore has been tried on Longhorn, EBS, or DigitalOcean volumes.
- The risk check's Rego is unit-tested, but it hasn't yet run against a real risky base commit.
- Operator-created workloads (such as database pods) aren't in any render, so only the dryrun Constraints see them.
- `argocd-initial-admin-secret` stays in the cluster until Argo CD SSO exists; deleting it now would lose admin access.
- Egress is unrestricted; tighten with Hubble data after audit mode.
- No test runs a cluster with `externalCni`; only its render and the bootstrap steps are checked.
- On doks there are no network policies and no WireGuard: DigitalOcean manages Cilium, so audit
  mode can't be turned on and policies would enforce immediately.
- argocd-agent's PKI (CA, server and client certificates, JWT key) is issued outside this project
  and stored in 1Password; whether the principal also needs the CA's private key is unverified
  until e2e.
- EKS paths and Longhorn can't be exercised locally.

## Planned

- **E2E on Talos.** Spin up Talos in Docker (`talosctl cluster create`) in CI, run
  bootstrap, core, and platform for the baremetal provider, and assert every Application
  reaches Synced and Healthy. Run it nightly, and on pull requests that change e2e-relevant
  paths, such as pins, bootstrap, or the cluster/ chart. Its main job is to catch version
  updates that break the stack. Expect Longhorn to need host support or test
  overrides there; it gets specified once the approach is proven.
- **DOKS in e2e.** A disposable DOKS cluster per run is a cheap real-cloud e2e target for the
  `doks` provider, alongside the Talos-in-Docker run.
- **Rego for in-cluster behavior.** Reuse the conftest policies, or Gatekeeper
  constraints, to assert behavior on a running cluster as part of e2e.
