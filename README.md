# Kubernetes platform

This project turns a fresh Kubernetes cluster into a working one: networking, GitOps, certificates, secrets, and
storage. It also offers optional components that many clusters need, such as monitoring, backups, ingress, and
policy. It runs on EKS, bare metal (Talos), and DigitalOcean (DOKS), and Argo CD delivers it.

You write one small file per cluster:

```yaml
clusterName: lab
provider: baremetal
gitRevision: vX.Y.Z # the release to run
components:
  cilium:
    lbIpPool: [10.10.0.0/28]
  longhorn: {}
  grafana: {}
```

## Quick start

1. Copy the example for your provider, and set its name, addresses, and 1Password references.
2. Commit it to a repo that Argo CD can read.
3. Point kubectl at the new cluster, and run `scripts/bootstrap-cluster` on the file.

[Bring up a cluster](docs/bring-up-a-cluster.md) has each step in full. After that, you change the cluster by pushing
changes to its file.

## Documentation

- [Bring up a cluster](docs/bring-up-a-cluster.md): from a fresh cluster to one that Argo CD manages.
- [Change a cluster's components](docs/change-components.md): add, remove, configure, or pin one.
- [Upgrade a cluster](docs/upgrade.md): move to a newer release, or back.
- [Component catalog](docs/catalog.md): every component, and what installs it.
- [Add-ons that left the catalog](docs/add-ons.md): what they were, and how to run one yourself.
- [Send telemetry from your application](docs/send-telemetry.md): for application teams.
- [Design](docs/design.md): how it works and why, with what each component needs.
- [Work on this repo](docs/development.md): layout, tests, releases, and how to add a component.

The specs in [`root.yass.yaml`](root.yass.yaml) and [`docs/spec/`](docs/spec/) are the contract the code is built
against. [`docs/adr/`](docs/adr/) records the decisions behind it.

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
driver and AWS Load Balancer Controller on EKS. You also choose a CNI on EKS and bare metal (Cilium or your own), and
default storage on bare metal. Everything else is opt-in.

**Before adding a component,** check that it passes all three:

1. It serves the cluster or many of its applications, not one application.
2. Several clusters want it. Until then, install it from [the cluster's own folder](docs/add-ons.md).
3. Someone will run it. Unused components still cost updates, tests, and specs.

Make it opt-in, unless the cluster or the delivery of the other components fails without it. See
[ADR 90](docs/adr/0090-install-only-what-a-cluster-needs-by-default.md).

## How it works

![The platform team edits one cluster file; Argo CD reads it and a release of this repo, and installs the core layer, then the platform layer](docs/diagrams/platform-overview.drawio.svg)

A cluster comes up in three layers. Each waits until the one before it is Synced and Healthy:

| Layer     | What                                                                                        | Installed by                      |
| --------- | ------------------------------------------------------------------------------------------- | --------------------------------- |
| bootstrap | Argo CD, Cilium unless you bring your own CNI, and the Prometheus CRDs with a metrics stack | `scripts/bootstrap-cluster`, once |
| core      | What the cluster itself uses, such as certificates, secrets, storage, DNS, and policy       | Argo CD, AppProject `core`        |
| platform  | What applications use, such as databases and backups. Empty until you list something        | Argo CD, AppProject `platform`    |

`cluster/` is a Helm chart, and its `values.yaml` is the catalog: every component with its chart, pinned version,
namespace, layer, providers, and sync wave. The chart combines the catalog with a cluster's file and renders one Argo CD
Application per component. Argo CD does that rendering from Git, so pushing a change to the file updates the cluster.
Argo CD also manages itself.

## What applications get

Application teams add a resource to their own namespace, and the platform runs what's behind it:

![What an application adds, which components act on it, and what the application gets, for telemetry, secrets, storage, traffic, and databases](docs/diagrams/platform-app-view.drawio.svg)
