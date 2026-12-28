---
number: 85
title: Opt-in Envoy AI Gateway as an Envoy Gateway extension
status: superseded
date: 2026-12-27
tags:
  - ai
links:
  - target: 89
    kind: supersededby
---

# Opt-in Envoy AI Gateway as an Envoy Gateway extension

## Context and Problem Statement

Clusters that already route through Envoy Gateway may want LLM and MCP routing on those same gateways,
instead of the separate data plane that agentgateway (ADR 84) runs. Envoy AI Gateway, renamed Agent Router
upstream, adds this to Envoy Gateway as an extension.

## Considered Options

- Opt-in Envoy AI Gateway beside agentgateway, in the core layer
- Only one AI gateway in the catalog
- Envoy AI Gateway in the platform layer

## Decision Outcome

Chosen option: opt-in `envoy-ai-gateway` in the core layer on EKS and bare metal, with its CRDs in
`envoy-ai-gateway-crds`. A cluster can enable it, agentgateway, both, or neither. They use separate
GatewayClasses, so neither sees the other's routes.

It belongs in core because enabling it changes a core entry: Envoy Gateway has to call the AI Gateway
controller for every route it configures. In the platform layer, a `coreOnly` cluster would get an Envoy
Gateway that waits for a controller nobody installs.

Envoy Gateway fails closed when the controller is unreachable, after a timeout that Envoy Gateway 1.10
added. Failing open could publish an AI route without its authorization.

The chart generates its webhook certificate and two encryption seeds on every render, which Argo CD would
turn into a rotation on every sync. cert-manager issues the certificate instead (ADR 36), and the seeds
come from Secrets in the config folder (ADR 81).

### Consequences

- Good, because AI routes share the gateways, addresses, and policies a cluster already has.
- Good, because its main APIs are `v1beta1`.
- Bad, because while its controller is down, no Envoy Gateway route on the cluster can change. Running proxies
  keep serving, but a new proxy pod can't start, and if Envoy Gateway restarts too, it has no routes to give one.
- Bad, because the same freeze lasts from enabling it until its controller runs, which needs both seed Secrets.
- Bad, because turning it off with its resources still present can hang the core sync: only its controller can
  clear their finalizers, and Argo CD removes the controller before the CRDs. It also puts that finalizer on every
  ReferenceGrant, so [design.md](../design.md) gives the order.
- Bad, because `QuotaPolicy` does nothing without a rate limit service, which this project doesn't install.
- Bad, because each release needs a matching Envoy Gateway version, so the two update together.
- Bad, because two AI gateways overlap, and a team has to choose. agentgateway also covers agent-to-agent traffic.
