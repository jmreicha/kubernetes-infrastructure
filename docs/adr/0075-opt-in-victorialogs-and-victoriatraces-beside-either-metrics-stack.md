---
number: 75
title: Opt-in VictoriaLogs and VictoriaTraces beside either metrics stack
status: accepted
date: 2026-12-24
tags:
  - observability
---

# Opt-in VictoriaLogs and VictoriaTraces beside either metrics stack

## Context and Problem Statement

Metrics have two opt-in stacks (ADR 65) and a Grafana (ADR 66), but logs stay on the nodes and
traces have nowhere to go. The OpenTelemetry operator is installed without a backend.

## Considered Options

- Standalone VictoriaLogs and VictoriaTraces charts that work with either metrics stack
- The VictoriaMetrics operator's VLSingle, VLAgent, and VTSingle, through victoria-metrics-k8s-stack
- Loki and Tempo

## Decision Outcome

Chosen option: two opt-ins in core, `victoria-logs` and `victoria-traces`, single-node, in
`monitoring`. `victoria-logs` brings its collector, which runs on every node. Applications send
traces through the cluster collector (ADR 78).

The operator ships with victoria-metrics-k8s-stack, so using it would tie logs and traces to that
stack and leave out kube-prometheus-stack. Loki and Tempo expect object storage beyond a single node,
which bare metal lacks. OpenObserve has its own decision (ADR 77).

When Grafana is enabled too, it gets a datasource for each. With both on, a span links to its pod's
logs, and a log line with a `trace_id` field links to its trace.

### Consequences

- Good, because logs, traces, and metrics are chosen separately and still link to each other.
- Good, because both drop their oldest data at 80 percent of the volume instead of filling it.
- Bad, because both are single-node: while one restarts, it can't be queried.
- Bad, because VictoriaTraces is before 1.0, so upgrades may break it.
- Bad, because neither has a login, and network policy only reports in audit mode (ADR 45), so any
  pod in the cluster can query them.
- Bad, because Grafana downloads the VictoriaLogs plugin when it starts, so it needs internet access.
