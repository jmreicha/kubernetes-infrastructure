---
number: 100
title: Label everything the platform installs
status: accepted
date: 2026-12-29
tags:
  - observability
  - system
---

# Label everything the platform installs

## Context and Problem Statement

A pod in `kube-system` didn't say whether the platform or an app team put it there, what it was for, or which file to edit
to change it. Only the Applications had a `category` label. Nothing below them did, so a metrics, logs, or cost query
couldn't group by it.

Helm has no setting that labels every object, and neither does an Argo CD Application with a Helm source. Each chart has
its own values for it, and a few have none.

## Considered Options

- Labels through each chart's own values, named per catalog entry
- Labels on Applications and namespaces only
- A mutating webhook that labels objects when they're created
- `component` and `type` as the keys, in place of `tier` and `category`

## Decision Outcome

Chosen option: labels through each chart's own values. Every entry lists the values that take labels in `labelValues`, and
the chart fills them in with `tier`, `category`, `provisioner`, `repo`, and what the cluster adds.

- Labels on Applications and namespaces are simpler, but they don't reach pods. `kube-system` also holds components of
  several categories, so its label couldn't name one.
- A webhook would cover every chart, but every create on the cluster would depend on it, and the labels wouldn't show in a
  render.
- Several charts, such as Argo CD's Redis, select pods by `component`, so setting it could cut pods off from their Service.

`repo` is the path to the cluster's values file, because that's the file to edit. A label value can't hold a slash, so
dots replace them.

### Consequences

- Good, because one label selector finds the platform's pods, or those of one category.
- Good, because the render tier fails when a chart update stops labeling its pods, or puts a label in a selector.
- Bad, because the release that adds this restarts most of the platform's pods, Cilium's included. So does any later
  change to the cluster's labels, or a move of its values file.
- Bad, because longhorn, kubevirt, cdi, openeverest, and argocd-agent have no value for pod labels. Only their
  Applications and namespaces carry them. Some other charts label their pods but not the Deployment around them.
- Bad, because OpenBao's pods take new labels only once someone deletes them, since its chart never restarts them.
- Bad, because a new entry needs its `labelValues` worked out by hand.
