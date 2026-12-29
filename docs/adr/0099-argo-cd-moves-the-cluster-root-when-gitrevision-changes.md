---
number: 99
title: Argo CD moves the cluster root when gitRevision changes
status: accepted
date: 2026-12-29
tags:
  - system
---

# Argo CD moves the cluster root when gitRevision changes

## Context and Problem Statement

The `cluster` Application owns Argo CD, Cilium, the AppProjects, and the two layer roots. Bootstrap created it, and no Git
change could move it, so an upgrade took two steps: raise `gitRevision`, then rerun bootstrap. Skip the second one, and the
layers run a new release with the old Argo CD, Cilium, and permissions.

## Considered Options

- Render the cluster root in its own layer, so Argo CD moves it
- Keep moving it with bootstrap
- Follow a branch instead of a release

## Decision Outcome

Chosen option: render the cluster root in its own layer. Raising `gitRevision` is then the whole upgrade.

- Keeping bootstrap in the loop lets a person choose when Argo CD and Cilium change, but it's easy to forget, and nothing
  shows that it was skipped.
- Following a branch gives up choosing when a cluster upgrades.

An Application that contains itself needs three guards:

- It's left out of its own health and its sync waves' health, or it would wait for itself. Argo CD applies its
  `ignore-healthcheck` annotation only to the first, so our health check for Applications applies it to the second.
- It syncs in the same wave as Argo CD and Cilium, before the layers, so it moves before it waits for any component.
- Argo CD never prunes it. A release from before this change doesn't render it, so going back to one would delete it, and
  everything under it. Bootstrap applies it server-side, so an older release's bootstrap can't take that setting away.

### Consequences

- Good, because one push upgrades everything, and the file in Git says what the cluster runs.
- Good, because bootstrap runs once per cluster, unless it's rebuilt.
- Bad, because merging a new `gitRevision` can restart Argo CD and Cilium right away.
- Bad, because a sync that is still waiting for a broken component ignores a newer `gitRevision` until someone stops it.
  Argo CD ties a sync to the release it started with. A sync timeout would fix that, but could also cut off a slow first
  install and leave it unfinished.
- Bad, because a cluster on an older release still needs bootstrap one more time.
- Bad, because turning on a component that is new in a release still takes a second push. The old release can read the
  new file first.
