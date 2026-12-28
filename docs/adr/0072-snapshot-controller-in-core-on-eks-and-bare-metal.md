---
number: 72
title: Snapshot controller in core on EKS and bare metal
status: accepted
date: 2026-12-24
tags:
  - storage
links:
  - target: 90
    kind: amendedby
---

# Snapshot controller in core on EKS and bare metal

## Context and Problem Statement

The EBS, Longhorn, Rook, NFS, and democratic-csi drivers can take CSI volume snapshots, but that
needs the snapshot CRDs and one snapshot controller per cluster, and nothing installed them.
Upstream (kubernetes-csi/external-snapshotter) ships manifests and no Helm chart.

## Considered Options

- The Piraeus `snapshot-controller` chart, always installed on EKS and bare metal
- Upstream's Kustomize manifests, sourced from git
- The controller bundled in the NFS CSI driver chart, or the EKS managed add-on
- Opt-in, like the extra CSI drivers

## Decision Outcome

Chosen option: the Piraeus `snapshot-controller` chart in core (wave 1, `kube-system`), always
installed on EKS and bare metal.

The chart runs the upstream image and tracks upstream releases, and one Application covers the CRDs
and the controller. Upstream's manifests need two paths, which a catalog entry can't express. The
bundled and managed variants each cover only one driver or provider. It's one small Deployment that
every CSI driver shares, so making it opt-in would add a setting without saving much.

DOKS is left out because DigitalOcean manages its CSI driver and documents VolumeSnapshots without
an install step.

### Consequences

- Good, because snapshots work the same way on both providers, and a backup tool can build on them.
- Good, because the CRDs are kept if the Application is removed, so existing VolumeSnapshots survive.
- Good, because the EBS snapshotter sidecar is forced on, so it doesn't depend on render order.
- Bad, because the chart comes from the Piraeus project, not from upstream.
- Bad, because snapshots still need a VolumeSnapshotClass per cluster; configuration objects come
  later (ADR 9).
- Bad, because a CSI snapshotter sidecar that starts before the CRDs exist may restart until they do.
- Bad, because a cluster that already has these CRDs, such as from the EKS add-on, must drop that
  copy first.
