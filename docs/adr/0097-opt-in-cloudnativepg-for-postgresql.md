---
number: 97
title: Opt-in CloudNativePG for PostgreSQL
status: accepted
date: 2026-12-29
tags:
  - data
---

# Opt-in CloudNativePG for PostgreSQL

## Context and Problem Statement

The platform's only PostgreSQL option is OpenEverest, which adds an API, a web UI, and its own way to describe a database.
Its 1.x chart doesn't install through Argo CD, and 2.0 is still an alpha. A cluster that needs only PostgreSQL needs
something smaller and stable.

## Considered Options

- CloudNativePG as its own opt-in component
- OpenEverest 1.x, with fixes for the chart objects that Argo CD can't sync
- OpenEverest 2.0 only
- PostgreSQL outside the cluster only

## Decision Outcome

Chosen option: CloudNativePG as its own opt-in component. It's one operator, and its chart has no install hooks, so Argo CD
syncs it as it is. The chart marks its CRDs to be kept, so turning the component off leaves the databases in place.

- Fixing OpenEverest 1.x means maintaining copies of its chart's objects until 2.0, and then migrating databases.
- OpenEverest 2.0 has no final release date, and an alpha is the wrong base for data that matters.
- A PostgreSQL outside the cluster stays an app's choice, but bare metal has no managed one to use.

OpenEverest 2.0 runs PostgreSQL through CloudNativePG too, so it uses this same operator (ADR 98).

### Consequences

- Good, because a cluster can run PostgreSQL without a second package manager in it.
- Good, because databases keep running while the operator is off.
- Bad, because nothing repairs a database or fails it over while the operator is off.
- Bad, because Renovate leaves its updates to a person, since OpenEverest's provider supports one operator release at a time.
- Bad, because the platform sets up no backups. Backups to object storage need the Barman Cloud plugin, which isn't in the catalog.
