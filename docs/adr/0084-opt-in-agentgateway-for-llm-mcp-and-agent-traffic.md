---
number: 84
title: Opt-in agentgateway for LLM MCP and agent traffic
status: superseded
date: 2026-12-27
tags:
  - ai
links:
  - target: 89
    kind: supersededby
---

# Opt-in agentgateway for LLM MCP and agent traffic

## Context and Problem Statement

Agents and LLM clients on a cluster each call providers and MCP servers directly, so keys, rate limits,
sign-in, and telemetry are spread across every client ([issue 326](https://github.com/jmreicha/kubernetes-platform/issues/326)).

## Considered Options

- Opt-in agentgateway, on the Gateway API CRDs that Envoy Gateway installs
- agentgateway with its own Gateway API CRDs entry
- bifrost, configured through a UI or API and stored in Postgres or on a volume
- LiteLLM, which had two critical security advisories in December 2026

## Decision Outcome

Chosen option: opt-in `agentgateway` in the platform layer on EKS and bare metal, because its whole
configuration is Kubernetes resources that Argo CD can sync, and it needs no database. Its CRDs come from
a second entry, `agentgateway-crds`, which installs with it one wave earlier.

Envoy Gateway stays the only owner of the Gateway API CRDs (ADR 29). agentgateway 1.8 supports Gateway
API 1.5 to 1.7, and Envoy Gateway 1.10 ships 1.6.1.

The platform installs the controller only. Gateways, routes, backends, policies, and provider keys belong
to the cluster's config folder.

### Consequences

- Good, because keys and rate limits live in one place, and the same gateway covers LLM, MCP, and agent traffic.
- Bad, because each Gateway gets a LoadBalancer Service unless its parameters say `ClusterIP`, and the
  network policies are in audit mode (ADR 45), so a gateway holding provider keys can be reachable from outside.
- Bad, because its own APIs are `v1alpha1`, so an upgrade can break a cluster's configuration.
- Bad, because an Envoy Gateway update that moves the Gateway API CRDs out of agentgateway's range breaks it.
- Bad, because turning it off deletes its CRDs, and every backend and policy with them.
- Bad, because DigitalOcean clusters can't have it: this project doesn't install or pin the Gateway API CRDs there.
