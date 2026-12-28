---
number: 94
title: Remove coreOnly because components decides what is installed
status: accepted
date: 2026-12-28
tags:
  - system
links:
  - target: 83
    kind: amends
---

# Remove coreOnly because components decides what is installed

## Context and Problem Statement

`coreOnly: true` stopped installation after the core layer. It dates from when the platform layer installed components
by default. Since everything in that layer is opt-in (ADR 83), `components` already decides the same thing, and
`coreOnly` could only hide a component that the cluster listed.

An empty platform layer has a catch: Argo CD won't sync an Application when the sync would delete everything in it,
unless the Application sets `allowEmpty`. So removing the last platform component left it running.

## Considered Options

- Remove `coreOnly`, always render the platform root Application, and set `allowEmpty` on it
- Remove `coreOnly`, and render the platform root only while a platform component is listed
- Keep `coreOnly`, and reject it beside a platform component

## Decision Outcome

Chosen option: remove `coreOnly`, always render the platform root Application, and set `allowEmpty` on it. One key then
decides what a cluster runs. Rendering the root only when needed would also work, but it deletes the last component
through two levels of Applications, and bootstrap would have to know when to expect the root.

### Consequences

- Good, because listing a component always installs it.
- Good, because Argo CD can uninstall the last platform component.
- Bad, because a cluster without platform components shows an empty Application.
- Bad, because a platform render that is empty by mistake would uninstall the layer. The chart guards
  against that by failing on a misspelled provider, component, or key.
- Bad, because every values file with `coreOnly` has to drop it.
