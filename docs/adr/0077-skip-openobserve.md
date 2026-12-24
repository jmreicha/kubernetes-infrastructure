---
number: 77
title: Skip OpenObserve
status: accepted
date: 2026-12-24
tags:
  - observability
---

# Skip OpenObserve

## Context and Problem Statement

OpenObserve stores logs, metrics, and traces and shows them in one UI. It could replace the metrics
stacks, Grafana, VictoriaLogs, and VictoriaTraces, or sit beside them as another opt-in. We looked at
version 1.3.0 and its Helm charts in December 2026. We read and rendered them but didn't run them.

## Considered Options

- Skip it, and keep the metrics stacks, Grafana, VictoriaLogs, and VictoriaTraces
- Add it as an opt-in alternative for logs and traces
- Replace the whole observability set with it

## Decision Outcome

Chosen option: skip it.

- **It replaces less than it seems to.** We would still need a scraper, node-exporter, and
  kube-state-metrics. The alert rules and Grafana dashboards that charts ship would need converting.
- **Upgrades are one-way.** Version 1.2.0 doesn't start on a database that 1.3.0 has migrated, so
  going back means restoring a backup. Argo CD can't roll that back.
- **Security fixes reach the charts late.** The project has 62 published advisories, 7 of them
  critical. The charts still default to 1.1.2, which predates fixes for 2 of the critical ones.
- **Access control is a paid feature.** Single sign-on and custom roles are in the enterprise edition
  only, which is free up to 50 GB a day under a commercial license.
- **High availability needs object storage,** PostgreSQL, and NATS. Bare metal has no object storage.

Storage isn't what rules it out: a single node runs on an ordinary volume.

Look again if its charts track current releases and upgrades can be rolled back, and we have object
storage on bare metal or want one UI with SQL over logs. The cluster collector (ADR 78) keeps that
cheap: applications wouldn't change, only the collector's exporters.

### Consequences

- Good, because the rules, dashboards, and ServiceMonitors that charts ship keep working as they are.
- Bad, because we run several components and two query languages (PromQL and LogsQL) instead of one
  pod with SQL.
