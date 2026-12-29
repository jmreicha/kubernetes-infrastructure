---
number: 96
title: Settings for one component go in its components entry
status: accepted
date: 2026-12-28
tags:
  - system
links:
  - target: 22
    kind: amends
  - target: 87
    kind: amends
---

# Settings for one component go in its components entry

## Context and Problem Statement

ADR 87 gave every component an entry under `components`, but some settings that only one component reads stayed at
the top level. `apiServerHost`, `apiServerPort`, and `lbIpPool` were for Cilium, and `region` and `vpcId` for the AWS
Load Balancer Controller. `domain` was for external-dns, and installed it without it being listed (ADR 22).
`kubernetesVersion` was only read by this repository's own checks.

Some of these can't be left out. Without its API server address, Cilium can't start, and the cluster loses its
network. Argo CD renders the chart without running the values policy, so the chart has to catch that too.

## Considered Options

- Move each setting to its component's entry, and have the catalog name the chart values a cluster has to set
- Move them, and check them only in the values policy
- Keep them at the top level, and make only external-dns opt-in

## Decision Outcome

Chosen option: move each setting to its component's entry, and have the catalog name the required ones in
`requiredValues`, per provider. Top-level keys then describe the cluster or how it's set up. A setting that is a value
of the chart goes under `values`. `lbIpPool` is a key of its own, because this project renders a Cilium resource from it.

`externalCni` and `defaultStorageClass` stay at the top level, because they say that a component is absent.

### Consequences

- Good, because listing a component is the only way to install it, external-dns included.
- Good, because a missing required value fails the render, in Argo CD as well as in CI.
- Good, because Talos and EKS defaults leave less to write.
- Bad, because every cluster has to change its values file, in the order docs/upgrade.md gives.
- Bad, because the chart values have the chart's names, such as `k8sServiceHost`, which a chart can rename.
