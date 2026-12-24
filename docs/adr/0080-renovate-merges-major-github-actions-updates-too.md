---
number: 80
title: Renovate merges major GitHub Actions updates too
status: accepted
date: 2026-12-24
tags:
  - system
links:
  - target: 73
    kind: amends
---

# Renovate merges major GitHub Actions updates too

## Context and Problem Statement

ADR 73 let Renovate merge minor, patch, and digest updates to GitHub Actions, but left major ones
for a person. Actions release majors often, so those pull requests pile up.

## Considered Options

- Merge every GitHub Actions update once it is seven days old and CI passes
- Keep major updates for a person

## Decision Outcome

Chosen option: merge every GitHub Actions update once it is seven days old and CI passes, as
`mise.toml` updates already do. The CI workflow uses every action this repo pins, so a major that
breaks one fails the pull request. Pre-commit hook majors still wait for a person.

### Consequences

- Good, because action updates need no attention unless they break CI.
- Bad, because a major that changes behavior without failing CI merges unseen.
