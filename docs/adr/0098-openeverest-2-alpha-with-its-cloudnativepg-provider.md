---
number: 98
title: OpenEverest 2 alpha with its CloudNativePG provider
status: accepted
date: 2026-12-29
links:
  - target: 33
    kind: supersedes
  - target: 103
    kind: amended-by
tags:
  - data
---

# OpenEverest 2 alpha with its CloudNativePG provider

## Context and Problem Statement

OpenEverest 1.x never finishes installing under Argo CD, because its chart depends on Helm hooks, and turning it off would
delete its databases. Upstream has replaced that design in 2.0, which is at its second alpha. No cluster runs 1.x from this
platform.

## Considered Options

- OpenEverest 2.0 alpha with its CloudNativePG provider
- Keep 1.x and maintain fixed copies of its chart's objects
- Remove OpenEverest until 2.0 is final

## Decision Outcome

Chosen option: OpenEverest 2.0 alpha with its CloudNativePG provider. Under Argo CD it installs, syncs again, and can be turned
off and on without losing a database.

- Fixing 1.x would be work that 2.0 throws away, and starting on it means a migration later.
- Removing it would leave us unable to try 2.0 and report problems while they are still cheap to fix.

Its CloudNativePG provider and the `cloudnative-pg` entry come with it, so there is one operator (ADR 97). The provider's
Barman Cloud plugin stays on, because the provider creates no database without that plugin's CRD. It runs in the
operator's namespace, the only place the operator looks for plugins. The Plugin Hub stays off,
because its installer is bound to cluster-admin. An exact pre-release now counts as an exact version, so a pin can name one.

### Consequences

- Good, because the bundled Operator Lifecycle Manager, and its access to everything in the cluster, is gone.
- Good, because the databases, their volumes, and their namespaces stay when it's turned off.
- Bad, because it's an alpha, so any update may break it. Renovate never merges those updates by itself.
- Bad, because it can't be turned off while a backup storage or monitoring destination is in use.
- Bad, because MySQL and MongoDB are gone until someone adds their providers.
- Bad, because there is no path here for a cluster that runs 1.x. Upstream has a separate migration tool.
