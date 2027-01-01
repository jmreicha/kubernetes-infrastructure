---
number: 101
title: Opt-in truenas-csi next to democratic-csi
status: superseded
date: 2026-12-31
tags:
  - storage
links:
  - target: 63
    kind: amends
  - target: 102
    kind: superseded-by
---

# Opt-in truenas-csi next to democratic-csi

Superseded by [102. Keep only what many clusters need in the catalog](0102-keep-only-what-many-clusters-need-in-the-catalog.md)

## Context and Problem Statement

`democratic-csi` is the only iSCSI driver in the catalog (ADR 63). It covers TrueNAS, any ZFS host, and Synology, but
v1.9.5 still uses TrueNAS's REST API, which is deprecated since 25.04. TrueNAS now publishes its own driver,
`truenas-csi`, which uses the WebSocket API of TrueNAS 25.10 and newer.

## Considered Options

- Add truenas-csi as a second opt-in, and keep democratic-csi
- Replace democratic-csi with truenas-csi
- Keep only democratic-csi

## Decision Outcome

Chosen option: add truenas-csi as a second opt-in, and keep democratic-csi. A TrueNAS user can compare the two on one
cluster, because each has its own driver name and StorageClass.

democratic-csi stays because it's the only one of the two that serves ZFS hosts and Synology. It also stays because
[truenas-csi issue 86](https://github.com/truenas/truenas-csi/issues/86) was open on 2026-12-31. It reports volumes on Talos
that fail to attach or detach after a stale iSCSI lock or a stray file. Version 1.5.0 fixes part of it.

### Consequences

- Good, because TrueNAS clusters can use the driver its vendor maintains.
- Good, because a cluster can try it on new volumes, and leave the ones on democratic-csi where they are.
- Bad, because there are two iSCSI drivers to keep up to date.
- Bad, because both use the node's own iSCSI tools, so a stuck lock there could block both.
- Bad, because volumes don't move between the drivers; changing driver means copying the data.
