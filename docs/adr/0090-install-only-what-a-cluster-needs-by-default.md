---
number: 90
title: Install only what a cluster needs by default
status: accepted
date: 2026-12-28
tags:
  - system
links:
  - target: 83
    kind: amends
  - target: 15
    kind: amends
  - target: 47
    kind: amends
  - target: 72
    kind: amends
  - target: 78
    kind: amends
  - target: 102
    kind: amended-by
---

# Install only what a cluster needs by default

## Context and Problem Statement

Even a minimal cluster got 10 to 15 core components, whether it used them or not. The homelab runs Gatekeeper, Envoy Gateway,
kor, kube-state-metrics, the OpenTelemetry operator, and the snapshot controller without using any of them, and
Gatekeeper alone takes about 590 MB there. Nothing said which kinds of component belong in this project, so the
list only grew.

## Considered Options

- Always install only what the cluster, or the delivery of the other components, fails without
- Keep the fuller default set, and let clusters turn parts of it off
- Also remove the data, identity, and delivery components from the catalog

## Decision Outcome

Chosen option: always install only what the cluster, or the delivery of the other components, fails without. That
leaves Argo CD, cert-manager, external-secrets, 1Password Connect, metrics-server, and the EKS storage and load
balancer drivers. gatekeeper, envoy-gateway, karpenter, and kor become opt-in.

kube-state-metrics, opentelemetry-operator, and snapshot-controller become opt-in too, and also come with the
components that need them, so a cluster doesn't have to know those dependencies. The catalog names them in
`installWith`.

The README states what the platform is for and gives a test for new components. The data, identity, and delivery
components stay, because opt-in costs a cluster nothing and several teams share the need for them.

### Consequences

- Good, because a minimal cluster runs 5 to 8 components, counting its CNI and storage, and its values file names everything else.
- Good, because there is a written reason to turn a new component down.
- Bad, because an upgrade uninstalls each of these from a cluster that doesn't list it, without an error.
- Bad, because Argo CD leaves a removed component's CRDs and custom resources behind with nothing managing them:
  Gateways and routes without envoy-gateway, and NodePools without karpenter. Someone has to clean them up.
- Bad, because a minimal cluster no longer reports workloads that break the baseline rules. Those only reported
  (ADR 47), and the Pod Security labels still apply.
