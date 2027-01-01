# Add-ons that left the catalog

These tools were in the catalog through v0.16.0. They were removed because few clusters need them, not because they
don't work. Each row has the chart and version last tested here, and links to the settings that worked, at that release.
This page isn't updated, so check for a newer version before you install one.

To use one, install it from the cluster's own config folder:

1. Add an Argo CD Application for the chart, in an AppProject that allows its repository and every namespace in its row.
   Set `syncOptions` to `CreateNamespace=true` and `ServerSideApply=true`. Some of these charts have CRDs that are too
   large to apply without the second one.
2. Copy the entry's `values` from the **Settings** link into `helm.valuesObject`. Replace the `{{ }}` templates, because
   Argo CD doesn't render them there. Copy its `ignoreDifferences` too, if it has any, and add
   `RespectIgnoreDifferences=true` to `syncOptions`.
3. If the row links a Secret, copy that ExternalSecret too.
4. If the tool needs host access, set `managedNamespaceMetadata` to label its namespace
   `pod-security.kubernetes.io/enforce: privileged`. Chaos Mesh, KubeVirt, CDI, Rook, Tailscale, and the two iSCSI drivers
   do, and so does node-exporter in `kube-prometheus-stack`.

Some of them relied on other components, which the catalog still has:

- **Storage drivers** (`csi-driver-nfs`, `democratic-csi`, `rook`, and `truenas-csi`) brought `snapshot-controller` along.
  List it under `components` to keep volume snapshots.
- **`kube-prometheus-stack`** took its CRDs and kube-state-metrics from other components. List `kube-state-metrics`, and set
  `crds.enabled: true` in the chart's values. The platform's own ServiceMonitors need `victoria-metrics-k8s-stack`, so
  without it, turn on each component's monitor through its `values`.

If several clusters end up running the same one, add it back to the catalog.

## Compute

| Add-on                    | What it does                     | Chart                                                                    | Namespace             | Version | At v0.16.0                                                                                         |
| ------------------------- | -------------------------------- | ------------------------------------------------------------------------ | --------------------- | ------- | -------------------------------------------------------------------------------------------------- |
| `cdi`                     | Disk images for virtual machines | `cdi` from `oci://ghcr.io/naval-group/kubevirt-stack-charts`             | `cdi`                 | 0.3.0   | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1261) |
| `keda`                    | Event-driven autoscaling         | `keda` from `https://kedacore.github.io/charts`                          | `keda`, `kube-system` | 2.21.2  | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1273) |
| `kubevirt`                | Virtual machines                 | `kubevirt` from `oci://ghcr.io/naval-group/kubevirt-stack-charts`        | `kubevirt`            | 0.2.0   | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1245) |
| `vertical-pod-autoscaler` | Resource recommendations         | `vertical-pod-autoscaler` from `https://kubernetes.github.io/autoscaler` | `vpa`                 | 0.9.0   | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1401) |

## Data

| Add-on           | What it does               | Chart                                                     | Namespace        | Version | At v0.16.0                                                                                         |
| ---------------- | -------------------------- | --------------------------------------------------------- | ---------------- | ------- | -------------------------------------------------------------------------------------------------- |
| `atlas-operator` | Database schema migrations | `atlas-operator` from `oci://ghcr.io/ariga/charts`        | `atlas-operator` | 0.8.1   | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1582) |
| `strimzi`        | Kafka operator             | `strimzi-kafka-operator` from `https://strimzi.io/charts` | `strimzi`        | 1.2.0   | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1480) |

## Networking

| Add-on               | What it does    | Chart                                                             | Namespace   | Version | At v0.16.0                                                                                                                                                                                                        |
| -------------------- | --------------- | ----------------------------------------------------------------- | ----------- | ------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `tailscale-operator` | Tailnet ingress | `tailscale-operator` from `https://pkgs.tailscale.com/helmcharts` | `tailscale` | 1.104.4 | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1597) [Secret](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/examples/config/tailscale-operator.yaml) |

## Observability

| Add-on                  | What it does                                  | Chart                                                                             | Namespace            | Version | At v0.16.0                                                                                         |
| ----------------------- | --------------------------------------------- | --------------------------------------------------------------------------------- | -------------------- | ------- | -------------------------------------------------------------------------------------------------- |
| `chaos-mesh`            | Chaos experiments                             | `chaos-mesh` from `https://charts.chaos-mesh.org`                                 | `chaos-mesh`         | 2.8.10  | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1440) |
| `k6-operator`           | Load tests                                    | `k6-operator` from `https://grafana.github.io/helm-charts`                        | `k6-operator-system` | 4.6.0   | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1423) |
| `kube-prometheus-stack` | Metrics and alerting on Prometheus            | `kube-prometheus-stack` from `https://prometheus-community.github.io/helm-charts` | `monitoring`         | 92.17.0 | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L872)  |
| `node-problem-detector` | Reports kernel and filesystem faults on nodes | `node-problem-detector` from `oci://ghcr.io/deliveryhero/helm-charts`             | `kube-system`        | 2.4.3   | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L804)  |

## Security

| Add-on         | What it does                       | Chart                                                          | Namespace      | Version  | At v0.16.0                                                                                                                                                                                                  |
| -------------- | ---------------------------------- | -------------------------------------------------------------- | -------------- | -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `authentik`    | Identity provider                  | `authentik` from `https://charts.goauthentik.io`               | `authentik`    | 2026.8.3 | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1842) [Secret](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/examples/config/authentik.yaml)    |
| `keycloak`     | Identity provider                  | `keycloakx` from `https://codecentric.github.io/helm-charts`   | `keycloak`     | 7.3.2    | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1874) [Secret](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/examples/config/keycloak.yaml)     |
| `oauth2-proxy` | Sign-in for apps without their own | `oauth2-proxy` from `https://oauth2-proxy.github.io/manifests` | `oauth2-proxy` | 10.7.4   | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1911) [Secret](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/examples/config/oauth2-proxy.yaml) |
| `openbao`      | Secrets manager                    | `openbao` from `https://openbao.github.io/openbao-helm`        | `openbao`      | 0.30.9   | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1746) [Secret](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/examples/config/openbao.yaml)      |

## Storage

| Add-on              | What it does                  | Chart                                                                                                 | Namespace        | Version | At v0.16.0                                                                                                                                                                                                   |
| ------------------- | ----------------------------- | ----------------------------------------------------------------------------------------------------- | ---------------- | ------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `csi-driver-nfs`    | NFS volumes                   | `csi-driver-nfs` from `https://raw.githubusercontent.com/kubernetes-csi/csi-driver-nfs/master/charts` | `kube-system`    | 4.13.6  | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L419)                                                                                                            |
| `democratic-csi`    | iSCSI volumes                 | `democratic-csi` from `https://democratic-csi.github.io/charts`                                       | `democratic-csi` | 0.15.1  | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L441) [Secret](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/examples/config/democratic-csi.yaml) |
| `rook`              | Default storage, on Rook Ceph | `rook-ceph` from `https://charts.rook.io/release`                                                     | `rook-ceph`      | v1.21.0 | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L384)                                                                                                            |
| `rook-ceph-cluster` | The Ceph cluster Rook runs    | `rook-ceph-cluster` from `https://charts.rook.io/release`                                             | `rook-ceph`      | v1.21.0 | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L396)                                                                                                            |
| `truenas-csi`       | iSCSI volumes on TrueNAS      | `truenas-csi` from `oci://ghcr.io/truenas/charts`                                                     | `truenas-csi`    | 1.5.0   | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L490) [Secret](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/examples/config/truenas-csi.yaml)    |

## System

| Add-on                 | What it does                          | Chart                                                                                           | Namespace                                                   | Version | At v0.16.0                                                                                                                                                                                           |
| ---------------------- | ------------------------------------- | ----------------------------------------------------------------------------------------------- | ----------------------------------------------------------- | ------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `arc`                  | GitHub Actions runner controller      | `gha-runner-scale-set-controller` from `oci://ghcr.io/actions/actions-runner-controller-charts` | `arc-systems`                                               | 0.15.1  | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1693) [Secret](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/examples/config/arc.yaml)   |
| `arc-runners`          | GitHub Actions runner pool            | `gha-runner-scale-set` from `oci://ghcr.io/actions/actions-runner-controller-charts`            | `arc-runners`                                               | 0.15.1  | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1705)                                                                                                   |
| `argocd-image-updater` | Image updates through Argo CD         | `argocd-image-updater` from `https://argoproj.github.io/argo-helm`                              | `argocd`                                                    | 1.3.1   | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1645)                                                                                                   |
| `crossplane`           | Cloud resources as Kubernetes objects | `crossplane` from `https://charts.crossplane.io/stable`                                         | `crossplane-system`                                         | 2.4.2   | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1617)                                                                                                   |
| `kargo`                | Promotion between environments        | `kargo` from `oci://ghcr.io/akuity/kargo-charts`                                                | `kargo`, `kargo-shared-resources`, `kargo-system-resources` | 1.12.3  | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1662) [Secret](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/examples/config/kargo.yaml) |
| `kor`                  | Finds unused resources                | `kor` from `https://yonahd.github.io/kor`                                                       | `kor`                                                       | 0.2.16  | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1213)                                                                                                   |
| `zot`                  | Pull-through registry cache           | `zot` from `https://zotregistry.dev/helm-charts`                                                | `zot`                                                       | 0.1.128 | [Settings](https://github.com/jmreicha/kubernetes-platform/blob/v0.16.0/cluster/values.yaml#L1169)                                                                                                   |
