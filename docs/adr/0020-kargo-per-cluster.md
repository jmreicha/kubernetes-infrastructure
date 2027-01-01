---
number: 20
title: Kargo per cluster
status: superseded
date: 2026-10-11
tags:
  - system
links:
  - target: 102
    kind: superseded-by
---

# Kargo per cluster

Superseded by [102. Keep only what many clusters need in the catalog](0102-keep-only-what-many-clusters-need-in-the-catalog.md)

## Context and Problem Statement

Backfilled from the former Decisions table in [design.md](../design.md) (row 20), first recorded in commit `5b0b4c6`.

## Considered Options

- Kargo per cluster, promoting within that cluster only
- Central Kargo control plane

## Decision Outcome

Chosen option: Kargo per cluster, promoting within that cluster only.

Fits Argo-per-cluster without a management cluster.
