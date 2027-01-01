---
number: 87
title: Configure each component in one components map
status: accepted
date: 2026-12-28
tags:
  - system
links:
  - target: 83
    kind: amends
  - target: 68
    kind: amends
  - target: 96
    kind: amended-by
  - target: 102
    kind: amended-by
---

# Configure each component in one components map

## Context and Problem Statement

A cluster can't run a chart version other than the one this project pins, so one bad release, or one
component that must wait, holds back every other upgrade. Nor can it set a chart value this project didn't
think to expose, and there are too many of those to expose one by one. Neither has an obvious place to go, because a
component's configuration is already in up to three places: its name in `enable`, its monitoring in
`monitor.add` or `monitor.remove`, and its settings in a block of their own, such as `velero` or `oauth2Proxy`.

## Considered Options

- One `components` map, keyed by catalog name, holding each component's version, monitoring, settings, and chart values
- The same map for versions only, with settings left in their own blocks
- The `enable` list plus a separate `versions` map
- The `enable` list, whose items are a name or a mapping with `name` and `version`

## Decision Outcome

Chosen option: one `components` map, because everything about a component is then in one entry, and deleting
the entry removes all of it. Helm also merges maps across values files, which it can't do with lists.

- **Versions only:** this one leaves a component split across two places and would need a second break later.
- **Separate `versions` map:** it breaks nothing, but keeps pins for components that are off.
- **Mixed list:** it breaks nothing, but Helm replaces lists instead of merging them.

Listing an opt-in component installs it. Components installed without being listed can be listed too, to change
them. Charts published in one release share one version, set on the component they belong to.

`values` passes any chart value through, merged over this project's values with the cluster's winning. The few
named settings stay. Most are ones a component can't run without, so leaving one out is rejected before anything
installs, and some set several values at once: Velero's `s3Url` also turns on path-style access and the
credentials Secret.

The chart checks the map itself, because Argo CD never runs the values policy.

### Consequences

- Good, because one cluster can hold back or move ahead one component without forking the catalog.
- Good, because a cluster can use any feature of a chart without waiting for this project to expose it.
- Good, because a misspelled component fails the render instead of being ignored.
- Bad, because it breaks every values file. The old keys fail the render with what to write instead, so Argo CD
  prunes nothing.
- Bad, because CI checks only the catalog's versions and values. A cluster that sets its own has to check them, and
  gets no Renovate updates from this repo for a version it sets.
- Bad, because `values` can undo a default this project relies on, such as a security setting, and only review catches it.
- Bad, because a chart upgrade can rename a value that only a cluster sets, and nothing here notices.
- Bad, because Cilium and Argo CD can be overridden too, and a wrong version of either can stop networking or
  deployments for the whole cluster.
