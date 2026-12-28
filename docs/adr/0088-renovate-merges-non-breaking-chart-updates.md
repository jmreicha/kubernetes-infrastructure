---
number: 88
title: Renovate merges non-breaking chart updates
status: accepted
date: 2026-12-28
tags:
  - system
links:
  - target: 73
    kind: amends
  - target: 89
    kind: amendedby
---

# Renovate merges non-breaking chart updates

## Context and Problem Statement

ADR 73 left every catalog update to a person, because CI renders charts and never runs them. Most of those
updates are small, and they fill Renovate's limit of five open pull requests. Since then most clusters track a
release instead of `main`, so a merge reaches them only when someone raises `gitRevision`.

## Considered Options

- Renovate merges the chart updates that shouldn't change behavior, once every check passes
- Renovate merges every minor and patch chart update
- People merge every chart update (ADR 73)

## Decision Outcome

Chosen option: Renovate merges the chart updates that shouldn't change behavior, once every check passes. A
version number alone doesn't show that, so these wait for a person:

- Major updates, and minor ones to a chart below 1.0, where a minor may break. Below 0.1, patches wait too.
- Minor updates to cilium, argo-cd, longhorn, rook, and authentik. Each publishes upgrade notes for its minors, and
  a bad one can stop networking, deployments, storage, or sign-in.
- Any update to envoy-gateway, envoy-ai-gateway, and velero, whose parts only work at matching versions.
- Images, plugins, and commits pinned in the catalog.
- A chart update that carries a breaking update of the application inside it. Renovate can't see that, so
  `scripts/check-chart-apps` compares both versions of the chart in CI.

An update that waits is titled `fix(deps)`, so merging it publishes a release. One that merges itself is
`chore(deps)` and ships with the next release.

### Consequences

- Good, because people see only the updates that need a decision.
- Good, because the check for hidden breaking updates isn't required, so a person can still merge past it.
- Bad, because CI still doesn't run most charts, so an update that breaks at run time can merge. The seven-day
  release age and `scripts/verify-risk` lower that risk.
- Bad, because a cluster that tracks `main` gets these updates without anyone looking at them.
- Bad, because a security patch that merges itself waits for the next release to reach the other clusters.
- Bad, because an update that `scripts/check-chart-apps` stops is still titled `chore(deps)`, so whoever merges
  it has to change the title.
