<!-- Generated from the Catalog in root.yass.yaml by scripts/catalog-docs. Edit the Catalog, not this file. -->

# Component catalog

Every component this platform can install, by category. To turn on one marked **Opt-in**, list it in
the cluster's values file, and to turn it off, remove it:

```yaml
components:
  grafana: {}
  keda:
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

| Component                 | What it does                     | Installed | Layer    | Providers  |
| ------------------------- | -------------------------------- | --------- | -------- | ---------- |
| `cdi`                     | Disk images for virtual machines | Opt-in    | platform | bare metal |
| `karpenter`               | Adds nodes on demand             | Opt-in    | core     | EKS        |
| `keda`                    | Event-driven autoscaling         | Opt-in    | platform | All        |
| `kubevirt`                | Virtual machines                 | Opt-in    | platform | bare metal |
| `vertical-pod-autoscaler` | Resource recommendations         | Opt-in    | platform | All        |

## Data

| Component                             | What it does                                           | Installed                     | Layer    | Providers |
| ------------------------------------- | ------------------------------------------------------ | ----------------------------- | -------- | --------- |
| `atlas-operator`                      | Database schema migrations                             | Opt-in                        | platform | All       |
| `cloudnative-pg`                      | PostgreSQL operator                                    | Opt-in, or with `openeverest` | platform | All       |
| `openeverest`                         | Self-service databases, with an API and web UI (alpha) | Opt-in                        | platform | All       |
| `openeverest-provider-cloudnative-pg` | PostgreSQL for OpenEverest, with backups               | With `openeverest`            | platform | All       |
| `strimzi`                             | Kafka operator                                         | Opt-in                        | platform | All       |

## Networking

| Component                      | What it does                                                  | Installed | Layer     | Providers       |
| ------------------------------ | ------------------------------------------------------------- | --------- | --------- | --------------- |
| `aws-load-balancer-controller` | AWS load balancers for Services and Ingresses                 | Always    | core      | EKS             |
| `cilium`                       | Pod network, network policy, and kube-proxy replacement       | Opt-in    | bootstrap | EKS, bare metal |
| `envoy-gateway`                | Gateway API ingress                                           | Opt-in    | core      | EKS, bare metal |
| `external-dns`                 | DNS records for Services, Ingresses, and Envoy Gateway routes | Opt-in    | core      | All             |
| `tailscale-operator`           | Tailnet ingress                                               | Opt-in    | platform  | All             |

## Observability

| Component                    | What it does                                      | Installed                                                                                                       | Layer     | Providers |
| ---------------------------- | ------------------------------------------------- | --------------------------------------------------------------------------------------------------------------- | --------- | --------- |
| `chaos-mesh`                 | Chaos experiments                                 | Opt-in                                                                                                          | platform  | All       |
| `grafana`                    | Dashboards                                        | Opt-in                                                                                                          | core      | All       |
| `k6-operator`                | Load tests                                        | Opt-in                                                                                                          | platform  | All       |
| `kube-prometheus-stack`      | Metrics and alerting on Prometheus                | Opt-in                                                                                                          | core      | All       |
| `kube-state-metrics`         | Metrics about Kubernetes objects                  | Opt-in, or with `kube-prometheus-stack` or `victoria-metrics-k8s-stack`                                         | core      | All       |
| `metrics-server`             | CPU and memory for kubectl top and autoscaling    | Always                                                                                                          | core      | All       |
| `node-problem-detector`      | Reports kernel and filesystem faults on nodes     | Opt-in                                                                                                          | core      | All       |
| `opentelemetry-operator`     | OpenTelemetry collectors and auto-instrumentation | Opt-in, or with `kube-prometheus-stack` or `victoria-metrics-k8s-stack` or `victoria-logs` or `victoria-traces` | core      | All       |
| `prometheus-operator-crds`   | ServiceMonitor and PodMonitor CRDs                | With `kube-prometheus-stack` or `victoria-metrics-k8s-stack`                                                    | bootstrap | All       |
| `victoria-logs`              | Log storage                                       | Opt-in                                                                                                          | core      | All       |
| `victoria-logs-collector`    | Container logs from every node                    | With `victoria-logs`                                                                                            | core      | All       |
| `victoria-metrics-k8s-stack` | Metrics and alerting on VictoriaMetrics           | Opt-in                                                                                                          | core      | All       |
| `victoria-traces`            | Trace storage                                     | Opt-in                                                                                                          | core      | All       |

## Security

| Component                      | What it does                                 | Installed         | Layer    | Providers |
| ------------------------------ | -------------------------------------------- | ----------------- | -------- | --------- |
| `authentik`                    | Identity provider                            | Opt-in            | platform | All       |
| `cert-manager`                 | Issues and renews TLS certificates           | Always            | core     | All       |
| `external-secrets`             | Kubernetes Secrets from 1Password            | Always            | core     | All       |
| `falco`                        | Alerts on suspicious system calls            | Opt-in            | core     | All       |
| `gatekeeper`                   | Admission policy engine                      | Opt-in            | core     | All       |
| `gatekeeper-templates-general` | General policy templates for Gatekeeper      | With `gatekeeper` | core     | All       |
| `gatekeeper-templates-psp`     | Pod security policy templates for Gatekeeper | With `gatekeeper` | core     | All       |
| `keycloak`                     | Identity provider                            | Opt-in            | platform | All       |
| `oauth2-proxy`                 | Sign-in for apps without their own           | Opt-in            | platform | All       |
| `onepassword-connect`          | 1Password Connect server and operator        | Always            | core     | All       |
| `openbao`                      | Secrets manager                              | Opt-in            | platform | All       |
| `tetragon`                     | eBPF process and network events              | Opt-in            | core     | All       |

## Storage

| Component                | What it does                                          | Installed                                                                                                 | Layer    | Providers       |
| ------------------------ | ----------------------------------------------------- | --------------------------------------------------------------------------------------------------------- | -------- | --------------- |
| `aws-ebs-csi-driver`     | EBS volumes and the default StorageClass              | Always                                                                                                    | core     | EKS             |
| `csi-driver-nfs`         | NFS volumes, next to the default storage              | Opt-in                                                                                                    | core     | bare metal      |
| `democratic-csi`         | iSCSI volumes, next to the default storage            | Opt-in                                                                                                    | core     | bare metal      |
| `local-path-provisioner` | Default storage, node-local and not replicated        | Opt-in                                                                                                    | core     | bare metal      |
| `longhorn`               | Default storage, replicated                           | Opt-in                                                                                                    | core     | bare metal      |
| `rook`                   | Default storage, on Rook Ceph                         | Opt-in                                                                                                    | core     | bare metal      |
| `rook-ceph-cluster`      | The Ceph cluster Rook runs                            | With `rook`                                                                                               | core     | bare metal      |
| `snapshot-controller`    | Volume snapshots                                      | Opt-in, or with `csi-driver-nfs` or `democratic-csi` or `longhorn` or `rook` or `truenas-csi` or `velero` | core     | EKS, bare metal |
| `truenas-csi`            | iSCSI volumes on TrueNAS, next to the default storage | Opt-in                                                                                                    | core     | bare metal      |
| `velero`                 | Backups to S3-compatible storage                      | Opt-in                                                                                                    | platform | All             |

## System

| Component                | What it does                                           | Installed  | Layer     | Providers  |
| ------------------------ | ------------------------------------------------------ | ---------- | --------- | ---------- |
| `arc`                    | GitHub Actions runner controller                       | Opt-in     | platform  | All        |
| `arc-runners`            | GitHub Actions runner pool                             | With `arc` | platform  | All        |
| `argo-cd`                | Syncs every component from Git                         | Always     | bootstrap | All        |
| `argocd-agent`           | Reports this cluster's Argo CD to a hub                | Opt-in     | core      | All        |
| `argocd-agent-principal` | The hub that Argo CD agents report to                  | Opt-in     | core      | All        |
| `argocd-image-updater`   | Image updates through Argo CD                          | Opt-in     | platform  | All        |
| `crossplane`             | Cloud resources as Kubernetes objects                  | Opt-in     | platform  | All        |
| `kargo`                  | Promotion between environments                         | Opt-in     | platform  | All        |
| `kor`                    | Finds unused resources                                 | Opt-in     | core      | All        |
| `reloader`               | Restarts annotated workloads when their config changes | Opt-in     | platform  | All        |
| `zot`                    | Pull-through registry cache                            | Opt-in     | core      | bare metal |
