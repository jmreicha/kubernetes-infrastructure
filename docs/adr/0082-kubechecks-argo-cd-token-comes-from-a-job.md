---
number: 82
title: kubechecks' Argo CD token comes from a Job
status: accepted
date: 2026-12-27
tags:
  - system
links:
  - target: 32
    kind: amends
  - target: 95
    kind: supersededby
---

# kubechecks' Argo CD token comes from a Job

## Context and Problem Statement

ADR 32 had bootstrap generate kubechecks' Argo CD API token, by signing in to the server as admin,
and seed it with the GitHub token. Once add-on Secrets moved to the cluster's config folder (ADR 81),
that was the last add-on-specific step left in the bootstrap.

## Considered Options

- A one-time Job in the platform layer generates the token, and the GitHub token comes from the config folder
- Keep generating the token at bootstrap (ADR 32)
- Mint the token offline from Argo CD's signing key

## Decision Outcome

Chosen option: a one-time Job in the platform layer, because it keeps the bootstrap free of add-ons and
uses Argo CD's own API. `argocd --core` can't manage accounts, so the Job signs in with
`argocd-initial-admin-secret`, generates the token, and writes it to `kubechecks-argocd-token`.
Minting it offline would depend on Argo CD's token format and its record of issued tokens.

### Consequences

- Good, because the bootstrap seeds only the Connect and values-repo Secrets.
- Bad, because the Job needs `argocd-initial-admin-secret`, so kubechecks must be enabled before that Secret is deleted.
- Bad, because the Job creates the kubechecks namespace ahead of its Application, so both must label it the same.
