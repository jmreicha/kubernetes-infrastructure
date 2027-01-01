---
number: 79
title: On-demand kind test for telemetry, backup, and VPA
status: accepted
date: 2026-12-24
tags:
  - system
links:
  - target: 102
    kind: amended-by
---

# On-demand kind test for telemetry, backup, and VPA

## Context and Problem Statement

The render and API tiers prove that manifests are valid, not that the parts work together. The
cluster collector (ADR 78), log and trace links (ADR 75), backups (ADR 74), and VPA (ADR 76) depend
on webhooks, injected pods, network policies, and hooks that only run on a cluster.

## Considered Options

- One script that installs those entries on kind, run on demand
- The same script on every pull request
- Talos in Docker, with the whole platform synced by Argo CD
- Mocks

## Decision Outcome

Chosen option: `scripts/verify-e2e`. It installs the entries at their pins on a kind cluster, plugs
in an application with one annotation, checks that its traces, logs, and metrics arrive, and backs
up, deletes, and restores its namespace. Run it before merging an upgrade of any of those entries.

It takes several minutes, needs Docker, and pulls many images, which is too much for every pull
request. Talos in Docker would cover more, but can't run Longhorn and needs the branch pushed for
Argo CD to read. The render tests already cover what mocks could.

Installs follow Argo CD: render, server-side apply, then hooks by phase. Helm 4's own install deletes
a hook's ServiceAccount before the hook Job uses it, which breaks cert-manager's startup check.
Network policies are enforced, although the platform only audits them (ADR 45).

### Consequences

- Good, because a restore, an injected application, and enforced policies are proven, not assumed.
- Bad, because nothing makes anyone run it, so it can fall behind the catalog.
- Bad, because its storage is a test driver. Snapshots on Longhorn, Rook Ceph, EBS, and DigitalOcean
  are still untested.
- Bad, because Argo CD itself isn't in it, so sync waves and health checks aren't covered.
