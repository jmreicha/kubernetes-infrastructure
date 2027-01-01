---
number: 19
title: Atlas for schema migrations
status: superseded
date: 2026-10-11
tags:
  - data
links:
  - target: 102
    kind: superseded-by
---

# Atlas for schema migrations

Superseded by [102. Keep only what many clusters need in the catalog](0102-keep-only-what-many-clusters-need-in-the-catalog.md)

## Context and Problem Statement

Backfilled from the former Decisions table in [design.md](../design.md) (row 19), first recorded in commit `5b0b4c6`.

## Considered Options

- Atlas for schema migrations
- SchemaHero

## Decision Outcome

Chosen option: Atlas for schema migrations.

Versioned and declarative, lints destructive changes.
