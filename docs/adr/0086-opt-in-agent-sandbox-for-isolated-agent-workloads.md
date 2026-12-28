---
number: 86
title: Opt-in Agent Sandbox for isolated agent workloads
status: superseded
date: 2026-12-27
tags:
  - ai
links:
  - target: 89
    kind: supersededby
---

# Opt-in Agent Sandbox for isolated agent workloads

## Context and Problem Statement

Agents run code nobody has reviewed, in sessions that hold state. A Deployment gives them no stable
identity, and a StatefulSet per session is awkward to create, pause, and clean up.

## Considered Options

- Opt-in Agent Sandbox from kubernetes-sigs, with its templates, claims, and warm pools
- kagent, which also brings an agent framework, and needs Postgres and Agent Substrate
- Plain Jobs or StatefulSets

## Decision Outcome

Chosen option: opt-in `agent-sandbox` in the platform layer on every provider, because it does only this
job, has a `v1beta1` API, and needs nothing else installed. The chart is published only in the project's git
repository, so the entry reads it from there at a release tag, as local-path-provisioner does (ADR 31).

The platform installs no RuntimeClass and creates no sandboxes. Without gVisor or Kata Containers, a sandbox
is an ordinary container that shares the node's kernel. On Talos both are system extensions, which belong to
the machine config, not to this project.

### Consequences

- Good, because any agent framework can use it, and kagent can still be added later.
- Bad, because its name promises more isolation than it gives until a cluster adds a sandboxed runtime.
- Bad, because turning it off deletes its CRDs, and every sandbox with them.
