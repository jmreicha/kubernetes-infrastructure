---
number: 76
title: Opt-in Vertical Pod Autoscaler
status: superseded
date: 2026-12-24
tags:
  - compute
links:
  - target: 102
    kind: superseded-by
---

# Opt-in Vertical Pod Autoscaler

Superseded by [102. Keep only what many clusters need in the catalog](0102-keep-only-what-many-clusters-need-in-the-catalog.md)

## Context and Problem Statement

Requests are guesses until something measures them. The Vertical Pod Autoscaler (VPA) recommends CPU
and memory requests from real use, and can apply them. It needs metrics-server, which core installs.

## Considered Options

- Opt-in VPA from the official chart, held to a version that supports the clusters' Kubernetes
- The Fairwinds chart
- The latest VPA
- Leaving it out

## Decision Outcome

Chosen option: opt-in `vertical-pod-autoscaler` in the platform layer, from the official chart at
0.9.0. That chart carries VPA 1.6, which supports Kubernetes 1.34. Later charts don't, so Renovate
is held below 0.10 until the clusters move up. We picked the official chart because it's released
with VPA itself.

VPA does nothing until a workload has a VerticalPodAutoscaler. Start each one with
`updateMode: "Off"`, which only recommends.

The webhook certificate comes from the chart's hook Jobs instead of cert-manager (ADR 36). The Jobs
keep an existing certificate, so nothing changes per render, and the chart can't use cert-manager
at this version without extra resources.

### Consequences

- Good, because installing it changes no workload.
- Good, because pods still start when its webhook is down (`failurePolicy: Ignore`).
- Bad, because the chart's README says it isn't ready for production use.
- Bad, because VPA and an autoscaler such as KEDA conflict when both act on a workload's CPU or
  memory. Use one of them, or keep VPA on `"Off"`.
- Bad, because the version limit has to be raised by hand when the clusters' Kubernetes version is.
