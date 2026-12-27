<!-- Generated from the Catalog in root.yass.yaml by scripts/catalog-docs. Edit the Catalog, not this file. -->

# Component catalog

Every component this platform can install, by category. To turn on one marked `enable`, add its name to
the cluster's values file, and to turn it off, remove the name:

```yaml
enable:
  - grafana
  - velero
```

Some also need settings or a Secret. `examples/<provider>-complete.yaml` shows them next to each component.

The **Installed** column says what puts a component on a cluster:

- **Always:** every cluster on its providers has it.
- **`enable`:** it's off until `enable` lists it.
- **With another component or setting:** it has no name of its own to enable, and comes with what's named.

Pinned versions are in `cluster/values.yaml`.

## AI

| Component               | What it does                            | Installed               | Layer    | Providers       |
| ----------------------- | --------------------------------------- | ----------------------- | -------- | --------------- |
| `agent-sandbox`         | Stateful sandbox pods for AI agents     | `enable`                | platform | All             |
| `agentgateway`          | Gateway for LLM, MCP, and agent traffic | `enable`                | platform | EKS, bare metal |
| `agentgateway-crds`     | CRDs for agentgateway                   | With `agentgateway`     | platform | EKS, bare metal |
| `envoy-ai-gateway`      | LLM and MCP routes on Envoy Gateway     | `enable`                | core     | EKS, bare metal |
| `envoy-ai-gateway-crds` | CRDs for Envoy AI Gateway               | With `envoy-ai-gateway` | core     | EKS, bare metal |

## Compute

| Component                 | What it does                     | Installed | Layer    | Providers  |
| ------------------------- | -------------------------------- | --------- | -------- | ---------- |
| `cdi`                     | Disk images for virtual machines | `enable`  | platform | bare metal |
| `karpenter`               | Adds nodes on demand             | Always    | core     | EKS        |
| `keda`                    | Event-driven autoscaling         | `enable`  | platform | All        |
| `kubevirt`                | Virtual machines                 | `enable`  | platform | bare metal |
| `vertical-pod-autoscaler` | Resource recommendations         | `enable`  | platform | All        |

## Data

| Component        | What it does                             | Installed | Layer    | Providers |
| ---------------- | ---------------------------------------- | --------- | -------- | --------- |
| `atlas-operator` | Database schema migrations               | `enable`  | platform | All       |
| `openeverest`    | PostgreSQL, MySQL, and MongoDB operators | `enable`  | platform | All       |
| `strimzi`        | Kafka operator                           | `enable`  | platform | All       |

## Networking

| Component                      | What it does                                                  | Installed     | Layer     | Providers       |
| ------------------------------ | ------------------------------------------------------------- | ------------- | --------- | --------------- |
| `aws-load-balancer-controller` | AWS load balancers for Services and Ingresses                 | Always        | core      | EKS             |
| `cilium`                       | Pod network, network policy, and kube-proxy replacement       | Always        | bootstrap | EKS, bare metal |
| `envoy-gateway`                | Gateway API ingress                                           | Always        | core      | EKS, bare metal |
| `external-dns`                 | DNS records for Services, Ingresses, and Envoy Gateway routes | With `domain` | core      | All             |
| `tailscale-operator`           | Tailnet ingress                                               | `enable`      | platform  | All             |

## Observability

| Component                    | What it does                                      | Installed                                                    | Layer     | Providers |
| ---------------------------- | ------------------------------------------------- | ------------------------------------------------------------ | --------- | --------- |
| `chaos-mesh`                 | Chaos experiments                                 | `enable`                                                     | platform  | All       |
| `grafana`                    | Dashboards                                        | `enable`                                                     | core      | All       |
| `k6-operator`                | Load tests                                        | `enable`                                                     | platform  | All       |
| `kube-prometheus-stack`      | Metrics and alerting on Prometheus                | `enable`                                                     | core      | All       |
| `kube-state-metrics`         | Metrics about Kubernetes objects                  | Always                                                       | core      | All       |
| `metrics-server`             | CPU and memory for kubectl top and autoscaling    | Always                                                       | core      | All       |
| `opentelemetry-operator`     | OpenTelemetry collectors and auto-instrumentation | Always                                                       | core      | All       |
| `prometheus-operator-crds`   | ServiceMonitor and PodMonitor CRDs                | With `kube-prometheus-stack` or `victoria-metrics-k8s-stack` | bootstrap | All       |
| `victoria-logs`              | Log storage                                       | `enable`                                                     | core      | All       |
| `victoria-logs-collector`    | Container logs from every node                    | With `victoria-logs`                                         | core      | All       |
| `victoria-metrics-k8s-stack` | Metrics and alerting on VictoriaMetrics           | `enable`                                                     | core      | All       |
| `victoria-traces`            | Trace storage                                     | `enable`                                                     | core      | All       |

## Security

| Component                      | What it does                                 | Installed | Layer    | Providers |
| ------------------------------ | -------------------------------------------- | --------- | -------- | --------- |
| `authentik`                    | Identity provider                            | `enable`  | platform | All       |
| `cert-manager`                 | Issues and renews TLS certificates           | Always    | core     | All       |
| `external-secrets`             | Kubernetes Secrets from 1Password            | Always    | core     | All       |
| `falco`                        | Alerts on suspicious system calls            | `enable`  | core     | All       |
| `gatekeeper`                   | Admission policy engine                      | Always    | core     | All       |
| `gatekeeper-templates-general` | General policy templates for Gatekeeper      | Always    | core     | All       |
| `gatekeeper-templates-psp`     | Pod security policy templates for Gatekeeper | Always    | core     | All       |
| `keycloak`                     | Identity provider                            | `enable`  | platform | All       |
| `oauth2-proxy`                 | Sign-in for apps without their own           | `enable`  | platform | All       |
| `onepassword-connect`          | 1Password Connect server and operator        | Always    | core     | All       |
| `openbao`                      | Secrets manager                              | `enable`  | platform | All       |
| `tetragon`                     | eBPF process and network events              | `enable`  | core     | All       |

## Storage

| Component                | What it does                                   | Installed   | Layer    | Providers       |
| ------------------------ | ---------------------------------------------- | ----------- | -------- | --------------- |
| `aws-ebs-csi-driver`     | EBS volumes and the default StorageClass       | Always      | core     | EKS             |
| `csi-driver-nfs`         | NFS volumes, next to the default storage       | `enable`    | core     | bare metal      |
| `democratic-csi`         | iSCSI volumes, next to the default storage     | `enable`    | core     | bare metal      |
| `local-path-provisioner` | Default storage, node-local and not replicated | `enable`    | core     | bare metal      |
| `longhorn`               | Default storage, replicated                    | `enable`    | core     | bare metal      |
| `rook`                   | Default storage, on Rook Ceph                  | `enable`    | core     | bare metal      |
| `rook-ceph-cluster`      | The Ceph cluster Rook runs                     | With `rook` | core     | bare metal      |
| `snapshot-controller`    | Volume snapshots                               | Always      | core     | EKS, bare metal |
| `velero`                 | Backups to S3-compatible storage               | `enable`    | platform | All             |

## System

| Component                | What it does                                           | Installed  | Layer     | Providers  |
| ------------------------ | ------------------------------------------------------ | ---------- | --------- | ---------- |
| `arc`                    | GitHub Actions runner controller                       | `enable`   | platform  | All        |
| `arc-runners`            | GitHub Actions runner pool                             | With `arc` | platform  | All        |
| `argo-cd`                | Syncs every component from Git                         | Always     | bootstrap | All        |
| `argocd-agent`           | Reports this cluster's Argo CD to a hub                | `enable`   | core      | All        |
| `argocd-agent-principal` | The hub that Argo CD agents report to                  | `enable`   | core      | All        |
| `argocd-image-updater`   | Image updates through Argo CD                          | `enable`   | platform  | All        |
| `crossplane`             | Cloud resources as Kubernetes objects                  | `enable`   | platform  | All        |
| `kargo`                  | Promotion between environments                         | `enable`   | platform  | All        |
| `kor`                    | Finds unused resources                                 | Always     | core      | All        |
| `kubechecks`             | Argo CD diffs on pull requests                         | `enable`   | platform  | All        |
| `reloader`               | Restarts annotated workloads when their config changes | `enable`   | platform  | All        |
| `zot`                    | Pull-through registry cache                            | `enable`   | core      | bare metal |
