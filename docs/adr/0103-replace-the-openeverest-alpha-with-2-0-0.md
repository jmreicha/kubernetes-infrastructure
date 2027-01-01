---
number: 103
title: Replace the OpenEverest alpha with 2.0.0
status: accepted
date: 2027-01-01
tags:
  - data
links:
  - target: 98
    kind: amends
---

# Replace the OpenEverest alpha with 2.0.0

## Context and Problem Statement

ADR 98 chose the OpenEverest 2.0 alpha, because 1.x can't sync under Argo CD. 2.0.0 came out on 2026-12-31, the first 2.x
release meant for production. It can't upgrade the alpha in place: every API moved from `v1alpha1` to `v1` with no
conversion. Its charts are no longer published where we got the alpha, so Renovate would never have offered it.

## Considered Options

- Move to 2.0.0, and replace the alpha
- Stay on the alpha

## Decision Outcome

Chosen option: move to 2.0.0, and replace the alpha. We rejected staying, because the alpha gets no more fixes, and every
database created on it has to be moved by hand later.

- OpenEverest and its CloudNativePG provider 1.0.0 both come from `oci://ghcr.io/openeverest/charts`.
- They run in `openeverest-system`, where upstream now installs by default. A cluster replaces the alpha anyway, so moving
  now costs nothing extra.
- One Application still installs the CRDs with OpenEverest. Upstream suggests a second one for them, because Helm never
  updates CRDs from a chart's `crds/` folder. Argo CD does.
- The rest of ADR 98 stands: one operator, the Barman Cloud plugin on, and the Plugin Hub off.

### Consequences

- Good, because OpenEverest is now meant for production, and its pods carry the platform's labels.
- Good, because it refuses to be removed while backup storage is in use, where the alpha got stuck halfway.
- Bad, because a cluster with the alpha has to delete its CRDs by hand, and every OpenEverest database with them. Until
  then Argo CD reports an error, and the alpha keeps running.
- Bad, because OpenEverest and its provider have to move together, so Renovate never merges their updates by itself.
