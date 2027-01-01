---
number: 102
title: Keep only what many clusters need in the catalog
status: accepted
date: 2027-01-01
links:
  - target: 54
    kind: supersedes
  - target: 10
    kind: supersedes
  - target: 13
    kind: supersedes
  - target: 18
    kind: supersedes
  - target: 19
    kind: supersedes
  - target: 20
    kind: supersedes
  - target: 61
    kind: supersedes
  - target: 62
    kind: supersedes
  - target: 63
    kind: supersedes
  - target: 67
    kind: supersedes
  - target: 69
    kind: supersedes
  - target: 70
    kind: supersedes
  - target: 71
    kind: supersedes
  - target: 76
    kind: supersedes
  - target: 92
    kind: supersedes
  - target: 101
    kind: supersedes
  - target: 23
    kind: amends
  - target: 65
    kind: amends
  - target: 79
    kind: amends
  - target: 87
    kind: amends
  - target: 90
    kind: amends
tags:
  - system
---

# Keep only what many clusters need in the catalog

## Context and Problem Statement

The catalog had grown to 61 components. Each one needs version updates, specs, tests, and examples, whether or not
anyone runs it, and few clusters would want most of them. The clusters that share this platform will grow to dozens.
Many of them want the same few tools, but no two want the same full set.

Where should the line sit between what this project offers and what each cluster installs by itself?

## Considered Options

- Keep the core, plus the tools that several clusters want
- Keep every component opt-in
- Keep only what every cluster needs
- Move the rest to a second catalog

## Decision Outcome

Chosen option: keep the core, plus the tools that several clusters want. 34 components stay, and 27 leave. A cluster
installs anything else from its own config folder. Once several clusters run the same tool, it moves into the catalog.

- We rejected keeping everything, because opt-in costs a cluster nothing, but it costs this project full upkeep.
- We rejected keeping only the core, because every cluster would then repeat its monitoring, backup, and policy setup.
- We rejected a second catalog, because it needs its own releases and tests, and still has to decide what belongs in it.

This adds a test to the ones in ADR 90: several clusters have to want the component. It also undoes parts of other
decisions. Strimzi no longer comes with OpenEverest (ADR 23), VictoriaMetrics is the only metrics stack (ADR 65), the e2e
test no longer covers VPA (ADR 79), and no entry follows another's version (ADR 87).

[Add-ons that left the catalog](../add-ons.md) records each removed tool, the version last tested, and where its
settings were, so nobody has to work them out again.

### Consequences

- Good, because there are fewer updates to review, and less to test.
- Good, because a cluster can add a tool without waiting for a release of this project.
- Good, because a values file that still lists a removed component fails to render and names it, so an upgrade can't
  uninstall it unseen.
- Bad, because a cluster that runs a removed tool now has to update and test it by itself.
- Bad, because moving a tool to the config folder uninstalls it first, which takes its data along unless you move it.
- Neutral, because the AppProjects keep listing the namespaces and cluster-wide kinds of the removed components, so that
  Argo CD can uninstall them.
