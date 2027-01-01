<!-- Generated from the Catalog in root.yass.yaml by scripts/catalog-docs. Edit the Catalog, not this file. -->

# Component catalog

Every component this platform can install, by category. To turn on one marked **Opt-in**, list it in
the cluster's values file, and to turn it off, remove it:

```yaml
components:
  grafana: {}
  reloader:
    version: <chart version>
```

Without `version`, a component runs the version pinned in `cluster/values.yaml`. An always-installed one can be
listed too, to change it. Some components need settings or a Secret;
`examples/<provider>-complete.yaml` shows them in place.

The **Installed** column says what puts a component on a cluster:

- **Always:** every cluster on its providers has it.
- **Opt-in:** it's off until `components` lists it.
- **Opt-in, or with another component:** it also comes with any of the ones named.
- **With another component or setting:** it can't be turned on by itself, and comes with what's named.

## Compute

| Component   | What it does         | Installed | Layer | Providers |
| ----------- | -------------------- | --------- | ----- | --------- |
| `karpenter` | Adds nodes on demand | Opt-in    | core  | EKS       |

## Data

| Component                             | What it does                                           | Installed                     | Layer    | Providers |
| ------------------------------------- | ------------------------------------------------------ | ----------------------------- | -------- | --------- |
| `cloudnative-pg`                      | PostgreSQL operator                                    | Opt-in, or with `openeverest` | platform | All       |
| `openeverest`                         | Self-service databases, with an API and web UI (alpha) | Opt-in                        | platform | All       |
| `openeverest-provider-cloudnative-pg` | PostgreSQL for OpenEverest, with backups               | With `openeverest`            | platform | All       |

## Networking

| Component                      | What it does                                                  | Installed | Layer     | Providers       |
| ------------------------------ | ------------------------------------------------------------- | --------- | --------- | --------------- |
| `aws-load-balancer-controller` | AWS load balancers for Services and Ingresses                 | Always    | core      | EKS             |
| `cilium`                       | Pod network, network policy, and kube-proxy replacement       | Opt-in    | bootstrap | EKS, bare metal |
| `envoy-gateway`                | Gateway API ingress                                           | Opt-in    | core      | EKS, bare metal |
| `external-dns`                 | DNS records for Services, Ingresses, and Envoy Gateway routes | Opt-in    | core      | All             |

## Observability

| Component                    | What it does                                      | Installed                                                                            | Layer     | Providers |
| ---------------------------- | ------------------------------------------------- | ------------------------------------------------------------------------------------ | --------- | --------- |
| `grafana`                    | Dashboards                                        | Opt-in                                                                               | core      | All       |
| `kube-state-metrics`         | Metrics about Kubernetes objects                  | Opt-in, or with `victoria-metrics-k8s-stack`                                         | core      | All       |
| `metrics-server`             | CPU and memory for kubectl top and autoscaling    | Always                                                                               | core      | All       |
| `opentelemetry-operator`     | OpenTelemetry collectors and auto-instrumentation | Opt-in, or with `victoria-metrics-k8s-stack` or `victoria-logs` or `victoria-traces` | core      | All       |
| `prometheus-operator-crds`   | ServiceMonitor and PodMonitor CRDs                | With `victoria-metrics-k8s-stack`                                                    | bootstrap | All       |
| `victoria-logs`              | Log storage                                       | Opt-in                                                                               | core      | All       |
| `victoria-logs-collector`    | Container logs from every node                    | With `victoria-logs`                                                                 | core      | All       |
| `victoria-metrics-k8s-stack` | Metrics and alerting on VictoriaMetrics           | Opt-in                                                                               | core      | All       |
| `victoria-traces`            | Trace storage                                     | Opt-in                                                                               | core      | All       |

## Security

| Component                      | What it does                                 | Installed         | Layer | Providers |
| ------------------------------ | -------------------------------------------- | ----------------- | ----- | --------- |
| `cert-manager`                 | Issues and renews TLS certificates           | Always            | core  | All       |
| `external-secrets`             | Kubernetes Secrets from 1Password            | Always            | core  | All       |
| `falco`                        | Alerts on suspicious system calls            | Opt-in            | core  | All       |
| `gatekeeper`                   | Admission policy engine                      | Opt-in            | core  | All       |
| `gatekeeper-templates-general` | General policy templates for Gatekeeper      | With `gatekeeper` | core  | All       |
| `gatekeeper-templates-psp`     | Pod security policy templates for Gatekeeper | With `gatekeeper` | core  | All       |
| `onepassword-connect`          | 1Password Connect server and operator        | Always            | core  | All       |
| `tetragon`                     | eBPF process and network events              | Opt-in            | core  | All       |

## Storage

| Component                | What it does                                   | Installed                              | Layer    | Providers       |
| ------------------------ | ---------------------------------------------- | -------------------------------------- | -------- | --------------- |
| `aws-ebs-csi-driver`     | EBS volumes and the default StorageClass       | Always                                 | core     | EKS             |
| `local-path-provisioner` | Default storage, node-local and not replicated | Opt-in                                 | core     | bare metal      |
| `longhorn`               | Default storage, replicated                    | Opt-in                                 | core     | bare metal      |
| `snapshot-controller`    | Volume snapshots                               | Opt-in, or with `longhorn` or `velero` | core     | EKS, bare metal |
| `velero`                 | Backups to S3-compatible storage               | Opt-in                                 | platform | All             |

## System

| Component                | What it does                                           | Installed | Layer     | Providers |
| ------------------------ | ------------------------------------------------------ | --------- | --------- | --------- |
| `argo-cd`                | Syncs every component from Git                         | Always    | bootstrap | All       |
| `argocd-agent`           | Reports this cluster's Argo CD to a hub                | Opt-in    | core      | All       |
| `argocd-agent-principal` | The hub that Argo CD agents report to                  | Opt-in    | core      | All       |
| `reloader`               | Restarts annotated workloads when their config changes | Opt-in    | platform  | All       |
