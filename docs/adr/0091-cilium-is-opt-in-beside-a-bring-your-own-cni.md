---
number: 91
title: Cilium is opt-in beside a bring-your-own CNI
status: accepted
date: 2026-12-28
tags:
  - networking
links:
  - target: 7
    kind: amends
  - target: 44
    kind: amends
  - target: 45
    kind: amends
---

# Cilium is opt-in beside a bring-your-own CNI

## Context and Problem Statement

Every EKS and bare metal cluster had to run this project's Cilium. A cluster that needs another CNI, such as Calico
or the AWS VPC CNI, couldn't use the platform at all. Unlike other components, a CNI can't just be left out: without
one no pod starts.

## Considered Options

- Cilium in `components`, or `externalCni: true` when the cluster brings its own
- Plain opt-in, with nothing said when no CNI is chosen
- Calico in the catalog beside Cilium
- Cilium always installed

## Decision Outcome

Chosen option: Cilium in `components`, or `externalCni: true` when the cluster brings its own. A file that chooses
neither, or both, fails to render, as with the default storage on bare metal (ADR 83). Plain opt-in was rejected
because an upgrade would uninstall the network of any cluster that hadn't listed Cilium yet.

With `externalCni`, the owner installs the CNI before bootstrap, which waits for the nodes to be Ready and leaves the
CNI and kube-proxy alone. Calico isn't in the catalog because nobody has asked to run it, and a second CNI would need
its own bootstrap path and tests.

### Consequences

- Good, because any CNI works, and nothing here has to know which.
- Good, because an upgrade can't remove Cilium by accident.
- Bad, because every EKS and bare metal values file has to add a line.
- Bad, because the owner of an external CNI also has to provide Service routing, LoadBalancer addresses on bare
  metal, network policies, and node-to-node encryption, all of which Cilium does here.
- Bad, because zot can't be used with it, since Cilium assigns its address.
- Bad, because switching a running cluster from one to the other takes its network down.
- Bad, because no test runs a cluster on another CNI.
