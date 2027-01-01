---
number: 61
title: Rook Ceph as an opt-in Longhorn alternative
status: superseded
date: 2026-10-14
tags:
  - storage
links:
  - target: 102
    kind: superseded-by
---

# Rook Ceph as an opt-in Longhorn alternative

Superseded by [102. Keep only what many clusters need in the catalog](0102-keep-only-what-many-clusters-need-in-the-catalog.md)

## Context and Problem Statement

Backfilled from the former Decisions table in [design.md](../design.md) (row 61), first recorded in commit `cbd5024`.

## Considered Options

- Rook Ceph as an opt-in alternative to Longhorn on bare metal, block pool only
- Running both
- CephFS and object store by default

## Decision Outcome

Chosen option: Rook Ceph as an opt-in alternative to Longhorn on bare metal, block pool only.

Replicated block storage on raw disks; one default StorageClass, so enabling rook requires disabling longhorn.
