---
number: 92
title: Opt-in node-problem-detector for kernel faults
status: superseded
date: 2026-12-28
tags:
  - observability
links:
  - target: 102
    kind: superseded-by
---

# Opt-in node-problem-detector for kernel faults

Superseded by [102. Keep only what many clusters need in the catalog](0102-keep-only-what-many-clusters-need-in-the-catalog.md)

## Context and Problem Statement

Kubernetes reports a node as healthy while its kernel logs disk errors, hung tasks, or a filesystem that went
read-only. Someone finds out when pods on it misbehave. None of the components here read the kernel log for this.

## Considered Options

- node-problem-detector, opt-in, reading only the kernel log
- node-problem-detector with the chart's defaults
- Rely on node-exporter and the metrics stacks' own rules
- Leave it out

## Decision Outcome

Chosen option: node-problem-detector, opt-in, reading only the kernel log. It's a Kubernetes project, and the kernel
log is the one source that EKS, Talos, and DOKS nodes all have. The chart's defaults were rejected because its Docker
monitor needs a systemd journal, and because it creates a file in the host's `/etc`, which is read-only on Talos.
node-exporter needs a metrics stack and doesn't turn kernel messages into node conditions or events.

### Consequences

- Good, because faults show up in `kubectl describe node`, even without a metrics stack.
- Good, because its alerts come with it when a metrics stack is on.
- Bad, because it's one more privileged pod on every node.
- Bad, because the project publishes no Helm chart, so this one comes from a third party, Delivery Hero.
- Bad, because it only reports. Nothing drains or replaces the node.
- Bad, because the detector was tested in a local container, not yet on a Talos node.
