---
number: 81
title: Add-on secrets come from the cluster's config folder
status: accepted
date: 2026-12-27
links:
  - target: 11
    kind: supersedes
tags:
  - security
---

# Add-on secrets come from the cluster's config folder

## Context and Problem Statement

ADR 11 had bootstrap seed every add-on Secret with `op read`, each named by an op:// reference in
the cluster values. Every add-on's Secret names and keys were then baked into the bootstrap and the
values schema, so a consumer such as a separate values repo couldn't call the bootstrap without
knowing this repo's internals, and every new add-on secret needed a bootstrap change (#316).

## Considered Options

- Bootstrap seeds only what Argo CD needs first; add-on Secrets are ExternalSecrets in the cluster's config folder
- Keep seeding every add-on Secret at bootstrap (ADR 11)
- Ship the ClusterSecretStore and ExternalSecrets in this repo's core layer

## Decision Outcome

Chosen option: bootstrap seeds only the 1Password Connect credentials and token and the values-repo
token, and add-on Secrets are ExternalSecrets in the cluster's config folder, because nothing else
has to exist before Argo CD runs, and the folder's owner already holds the vault.

The config folder is the one holding `valuesRepo.path`; the `config` Application syncs it in its own
AppProject. The core layer still installs no ClusterSecretStore (docs/spec/core), so the store and
the ExternalSecrets are the owner's configuration. `examples/config/` has one per add-on Secret.

### Consequences

- Good, because the bootstrap knows nothing about add-ons, and the values schema carries no add-on refs.
- Good, because add-on secrets rotate through 1Password without re-running anything.
- Bad, because an add-on's Secret only appears once external-secrets and Connect run, so its
  Application stays degraded until then.
- Bad, because the config AppProject can write anywhere in the cluster.
