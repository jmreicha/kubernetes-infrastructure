---
number: 78
title: Operator-managed cluster collector for OTLP
status: accepted
date: 2026-12-24
tags:
  - observability
links:
  - target: 9
    kind: amends
  - target: 90
    kind: amendedby
---

# Operator-managed cluster collector for OTLP

## Context and Problem Statement

Applications should be able to plug into the platform's telemetry without knowing which backend a
cluster runs. The OpenTelemetry operator is in core but had nothing to run, and ADR 75 had
applications writing straight to VictoriaTraces, with no pod names, no retries, and an
unauthenticated port open to the whole cluster.

## Considered Options

- A collector and a shared Instrumentation run by the operator, rendered by this chart
- The opentelemetry-collector chart
- The opentelemetry-kube-stack chart
- No collector, with applications writing to each backend

## Decision Outcome

Chosen option: when a metrics stack, `victoria-logs`, or `victoria-traces` is enabled, core runs one
collector through the operator. Applications send OTLP to `otel-collector.opentelemetry`, on port
4317 for gRPC or 4318 for HTTP. The collector adds the sender's pod, namespace, and workload, and
forwards each signal to whichever backend is enabled. A signal without a backend is refused, so the
sender sees an error.

The shared Instrumentation, `opentelemetry/default`, lets a pod plug in with one annotation. It sends
traces and metrics. Logs are off there because container output is already collected, and a pod turns
them on by setting `OTEL_LOGS_EXPORTER` to `otlp`.

There's no new setting. A collector without a backend is useless, and a backend without a collector is
harder to use. This departs from ADR 9 because nothing here needs input from the cluster's owner.

The opentelemetry-collector chart can't provide an Instrumentation and would leave the operator idle.
The opentelemetry-kube-stack chart gives its collector read access to every Secret and brings its own
scraping, node metrics, and cleanup Job, most of which we would turn off.

### Consequences

- Good, because applications use one address that stays the same when a backend changes.
- Good, because no application needs to reach a backend, so network policy can allow only the
  collector.
- Bad, because Cilium still runs in policy audit mode (ADR 45), which reports that traffic without
  blocking it. Until it enforces, any pod can read and write the backends directly.
- Bad, because any pod in the cluster can send telemetry, under any service name. OTLP has no login.
- Bad, because DOKS has no network policies here, so backends stay open to every pod there.
- Bad, because the collector queues in memory. It retries while a backend restarts, but loses what is
  queued if it restarts itself.
- Bad, because Prometheus rejects delta metrics, which some SDKs can be set to send.
