---
number: 89
title: Remove the AI components from the catalog
status: accepted
date: 2026-12-28
tags:
  - system
links:
  - target: 84
    kind: supersedes
  - target: 85
    kind: supersedes
  - target: 86
    kind: supersedes
  - target: 88
    kind: amends
---

# Remove the AI components from the catalog

## Context and Problem Statement

The catalog offered agentgateway, Envoy AI Gateway, and Agent Sandbox (ADRs 84 to 86). No cluster uses them. Each
still needs version updates, tests, and specs, and both gateways only work with some Envoy Gateway releases.

## Considered Options

- Remove all three
- Keep them opt-in
- Keep only agentgateway

## Decision Outcome

Chosen option: remove all three, because the platform is for what a cluster needs, and these serve one kind of
application. Opt-in costs a cluster nothing, but it costs this project the same upkeep as a component everyone runs.

Envoy Gateway no longer has to match an AI gateway's version. Its patch updates merge themselves again, and its
minor ones still wait for a person, which changes the list in ADR 88.

### Consequences

- Good, because Envoy Gateway can update without waiting for an AI gateway to support the new version.
- Good, because a values file that still lists one fails to render and names it, so an upgrade can't uninstall it unseen.
- Bad, because a cluster that wants one has to install it and keep it up to date itself.
