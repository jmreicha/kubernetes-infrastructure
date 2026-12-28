---
number: 73
title: Renovate merges tooling updates once CI passes
status: accepted
date: 2026-12-24
tags:
  - system
links:
  - target: 80
    kind: amendedby
  - target: 88
    kind: amendedby
---

# Renovate merges tooling updates once CI passes

## Context and Problem Statement

Development and CI tools release often, and their updates waited for a person until they filled
Renovate's limit of five open pull requests. New updates then stopped, and yass fell twelve minor
versions behind. A CI job was meant to merge every Renovate pull request, catalog charts included,
but branch protection required checks that no longer existed, so it merged none.

## Considered Options

- Renovate merges tooling updates after every check passes; people merge catalog updates
- Merge every Renovate update that passes CI
- Merge nothing automatically, with a higher pull request limit

## Decision Outcome

Chosen option: Renovate merges tooling updates after every check passes; people merge catalog
updates. Tooling means `mise.toml`, pre-commit hooks, GitHub Actions, and
`tests/tool-versions.env`. Major updates to hooks and actions still wait for a person.

CI runs these tools, so a passing run is good evidence for them. It is weaker evidence for a chart:
CI renders charts and never runs them, and Argo CD deploys whatever lands on `main`.

Three tools are held back. Helm and Kustomize follow the pinned Argo CD (ADR 26), and
`scripts/check-argo-tools` fails when they drift. kubectl takes patch updates only, to stay on the
clusters' Kubernetes minor version.

### Consequences

- Good, because tools stay current and don't use up the pull request limit.
- Good, because CI no longer needs a token that can approve and merge.
- Bad, because a compromised tool release could merge unseen; the seven-day release age lowers
  that risk but doesn't remove it.
- Bad, because an Argo CD update that bundles another Helm or Kustomize fails CI until a person
  bumps that tool in the same pull request.
- Bad, because kubectl's minor version is a manual change when clusters are upgraded.
