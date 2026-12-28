---
number: 93
title: Platform components may write to namespaces outside their layer
status: accepted
date: 2026-12-28
tags:
  - security
links:
  - target: 41
    kind: amends
---

# Platform components may write to namespaces outside their layer

## Context and Problem Statement

ADR 41 limits each layer's AppProject to the namespaces of its own catalog entries. Argo CD refuses to sync or delete
an object in any other namespace. KEDA, OpenEverest, and Kargo also write outside their own namespace, so their
Applications couldn't sync. KEDA is the hard case: its metrics API needs a RoleBinding in `kube-system`, which belongs
to the core layer.

## Considered Options

- List each extra namespace on the catalog entry that needs it
- Allow the platform project every namespace
- List an extra namespace only while its component is installed
- Drop the components that need one

## Decision Outcome

Chosen option: list each extra namespace on the catalog entry that needs it, in `extraNamespaces`. The project allows
it whether or not the component is installed, because Argo CD needs the permission to clean up after a removal. Allowing
every namespace would give up the limit for good, when three entries need five more namespaces and `kube-system`.

### Consequences

- Good, because the three components can sync, and Argo CD can remove them.
- Good, because each exception is named next to the entry that needs it, and a render check fails on any other.
- Bad, because every platform Application may write namespaced objects to `kube-system`, even without KEDA. The platform
  project could already create ClusterRoleBindings, so this adds little to what it can reach.
- Bad, because the charts create the other extra namespaces themselves, without this project's Pod Security labels or
  its default-deny policy.
