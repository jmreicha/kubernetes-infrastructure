---
number: 95
title: Remove kubechecks because it is not a platform component
status: accepted
date: 2026-12-28
links:
  - target: 32
    kind: supersedes
  - target: 82
    kind: supersedes
tags:
  - system
---

# Remove kubechecks because it is not a platform component

## Context and Problem Statement

kubechecks comments on pull requests with the diff Argo CD would apply. It serves the people who change a GitOps
repository, not the cluster or the applications on it, so it doesn't meet the README's test for a component.

It also cost more than other opt-in entries. Argo CD carried a local account and a role for it on every cluster, a
Job generated its token, a network policy let it reach the Argo CD API, and it needed a public webhook address.

## Considered Options

- Remove kubechecks from the catalog
- Keep it opt-in, with its webhook address as a setting

## Decision Outcome

Chosen option: remove kubechecks from the catalog. A team that wants it can install it as an application of its own,
with an Argo CD account set through `components.argo-cd.values`.

### Consequences

- Good, because Argo CD no longer has an account that most clusters never used.
- Good, because the platform no longer runs a Job that signs in to Argo CD as admin.
- Neutral, because the platform AppProject keeps listing the `kubechecks` namespace, so that Argo CD can uninstall it
  from a cluster that still runs it.
