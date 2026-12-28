---
number: 83
title: Everything optional is opt-in through enable
status: accepted
date: 2026-12-27
links:
  - target: 21
    kind: supersedes
  - target: 53
    kind: supersedes
  - target: 87
    kind: amendedby
  - target: 90
    kind: amendedby
  - target: 94
    kind: amendedby
tags:
  - system
---

# Everything optional is opt-in through enable

## Context and Problem Statement

Since ADR 53, optional entries were on unless a cluster listed them in `disable`, and opt-in entries were
off unless it listed them in `enable`. Reading what a cluster runs meant knowing which of the two kinds
each entry was. A small cluster listed a dozen names under `disable` to say it wanted none of them, and
every optional entry added to the catalog turned itself on in every cluster at the next upgrade.

## Considered Options

- One `enable` list; every entry that isn't always installed is opt-in
- Two lists with opposite defaults, `disable` and `enable` (ADRs 21 and 53)
- One `enable` list, with bare metal still falling back to Longhorn when no storage is named

## Decision Outcome

Chosen option: one `enable` list, because the values file then names everything the cluster adds to the
required entries. A default storage choice was rejected because it would be the one component that
installs without being named. Bare metal names exactly one of longhorn, rook, or local-path-provisioner
in `enable`, or sets `defaultStorageClass`.

A values file that still has `disable`, or a bare metal one without exactly one storage choice, is
rejected by the values policy. The chart refuses to render it too: Argo CD prunes what a render drops,
and only bootstrap runs the policy, so an upgrade would otherwise uninstall the storage under running
workloads.

### Consequences

- Good, because the values file reads as the list of what the cluster runs.
- Good, because a new catalog entry changes no existing cluster until one asks for it.
- Bad, because it breaks every values file: each must list the formerly default entries it wants to keep.
- Bad, because only `disable` and storage are caught. A file with neither problem, such as one for EKS that never
  set `disable`, renders without its formerly default entries, and Argo CD uninstalls them.
- Bad, because `cdi` no longer comes with `kubevirt`; enable both. `cdi` alone is rejected.
