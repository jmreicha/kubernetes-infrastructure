# Send telemetry from your application

Plug an application into the cluster's metrics, logs, and traces. This works on any cluster that
enables a metrics stack, `victoria-logs`, or `victoria-traces`. A cluster stores only the signals it
has a backend for.

## Logs

Write them to standard output. With `victoria-logs` enabled they're already collected, and you're
done. Write JSON with a `trace_id` field to link each log line to its trace in Grafana.

## Traces and metrics without code changes

Add one annotation to the pod template. For Java, Node.js, Python, and .NET, use
`inject-java`, `inject-nodejs`, `inject-python`, or `inject-dotnet`:

```yaml
spec:
  template:
    metadata:
      annotations:
        instrumentation.opentelemetry.io/inject-java: opentelemetry/default
```

The next pod that starts is instrumented and sends traces and metrics.

## Traces and metrics from an OpenTelemetry SDK

If the application already uses an OpenTelemetry SDK, in any language, use `inject-sdk`. It only sets
the `OTEL_*` environment variables:

```yaml
instrumentation.opentelemetry.io/inject-sdk: opentelemetry/default
```

To configure the SDK yourself, send OTLP to one of these addresses:

| Protocol | Endpoint                                   |
| -------- | ------------------------------------------ |
| HTTP     | `http://otel-collector.opentelemetry:4318` |
| gRPC     | `http://otel-collector.opentelemetry:4317` |

You don't need to set pod or namespace names. The collector adds them.

## Logs through OpenTelemetry

Annotated pods don't send logs, because their standard output is collected already. To send them
through OpenTelemetry as well, set this on the container. Lines you also print are then stored twice.

```yaml
env:
  - name: OTEL_LOGS_EXPORTER
    value: otlp
```

## Prometheus metrics

If the application serves a `/metrics` page, create a ServiceMonitor or PodMonitor in its own
namespace instead. Either metrics stack picks it up. Your namespace's network policy must let
`monitoring` in.

## Dashboards

Put a dashboard's JSON in a ConfigMap labelled `grafana_dashboard: "1"`, in any namespace. Grafana
loads it when `grafana` is enabled.

## If nothing arrives

- **The application logs a 404 or `Unimplemented` error:** the cluster has no backend for that signal.
- **The annotation did nothing:** it's on the Deployment instead of the pod template, or the pod
  hasn't restarted since you added it.
