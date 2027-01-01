---
number: 10
title: Install KubeVirt and CDI custom resources
status: superseded
date: 2026-10-11
tags:
  - compute
links:
  - target: 102
    kind: superseded-by
---

# Install KubeVirt and CDI custom resources

Superseded by [102. Keep only what many clusters need in the catalog](0102-keep-only-what-many-clusters-need-in-the-catalog.md)

## Context and Problem Statement

Backfilled from the former Decisions table in [design.md](../design.md) (row 10), first recorded in commit `5b0b4c6`.

## Considered Options

- Exception: KubeVirt and CDI CRs installed

No alternatives were recorded.

## Decision Outcome

Chosen option: Exception: KubeVirt and CDI CRs installed.

Operators deploy nothing without them.
