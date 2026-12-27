{{/* Fails the render on values that would drop running components: a clean render makes Argo CD prune them (ADR 83). */}}
{{- define "apps.checkValues" -}}
{{- if hasKey .Values "disable" -}}
{{- fail "disable is gone: nothing optional is installed by default; remove it and list every entry to keep in enable" -}}
{{- end -}}
{{- if eq .Values.provider "baremetal" -}}
{{- $storage := list -}}
{{- range list "longhorn" "rook" "local-path-provisioner" }}{{ if has . ($.Values.enable | default list) }}{{ $storage = append $storage . }}{{ end }}{{ end -}}
{{- with .Values.defaultStorageClass }}{{ $storage = append $storage . }}{{ end -}}
{{- if ne (len $storage) 1 -}}
{{- fail (printf "bare metal needs exactly one default storage: longhorn, rook, or local-path-provisioner in enable, or defaultStorageClass; got %v" $storage) -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/* Whether a catalog entry is installed: its provider, the enable list for optIn entries, and its `when` template. */}}
{{- define "apps.enabled" -}}
{{- $e := .entry -}}{{- $v := .root.Values -}}
{{- $ok := has $v.provider $e.providers -}}
{{- if $e.optIn -}}{{- $ok = and $ok (has $e.name ($v.enable | default list)) -}}{{- end -}}
{{- if and $ok $e.when -}}{{- $ok = eq (tpl $e.when .root | trim) "true" -}}{{- end -}}
{{- $ok -}}
{{- end -}}

{{/* Sync options, retry, and finalizer shared by every Application (GitOpsConventions). */}}
{{- define "apps.syncPolicy" -}}
syncPolicy:
  automated:
    prune: true
    selfHeal: true
  retry:
    limit: 5
    refresh: true
    backoff:
      duration: 10s
      factor: 2
      maxDuration: 3m
  syncOptions:
    - CreateNamespace=true
    - ServerSideApply=true
{{- end -}}


{{/* Namespaces each layer deploys into: {layer: [ns]} for enabled entries. */}}
{{- define "apps.namespaces" -}}
{{- $out := dict "bootstrap" (list "argocd") "core" (list) "platform" (list) -}}
{{- range .Values.catalog -}}
{{- if eq (include "apps.enabled" (dict "entry" . "root" $)) "true" -}}
{{- $_ := set $out .layer (append (get $out .layer) .namespace | uniq) -}}
{{- end -}}
{{- end -}}
{{- toYaml $out -}}
{{- end -}}

{{/* Namespaces each layer's charts create beside their own (extraNamespaces), for its AppProject. */}}
{{- define "apps.extraNamespaces" -}}
{{- $out := dict "bootstrap" (list) "core" (list) "platform" (list) -}}
{{- range .Values.catalog -}}
{{- if eq (include "apps.enabled" (dict "entry" . "root" $)) "true" -}}
{{- $_ := set $out .layer (concat (get $out .layer) (.extraNamespaces | default list) | uniq) -}}
{{- end -}}
{{- end -}}
{{- toYaml $out -}}
{{- end -}}

{{/* Repositories each layer sources from: {layer: [repoURL]}, as Argo CD sees them. */}}
{{- define "apps.repos" -}}
{{- $out := dict "bootstrap" (list) "core" (list) "platform" (list) -}}
{{- range .Values.catalog -}}
{{- if eq (include "apps.enabled" (dict "entry" . "root" $)) "true" -}}
{{- $_ := set $out .layer (append (get $out .layer) (.repoURL | trimPrefix "oci://") | uniq) -}}
{{- end -}}
{{- end -}}
{{- toYaml $out -}}
{{- end -}}

{{/* Pod Security labels for a namespace (docs/spec/security). */}}
{{- define "apps.psaLabels" -}}
pod-security.kubernetes.io/enforce: {{ ternary "privileged" "baseline" (has .ns .root.Values.privilegedNamespaces) }}
pod-security.kubernetes.io/warn: restricted
pod-security.kubernetes.io/audit: restricted
{{- end -}}

{{/* The enabled metrics stack (ADR 65), or empty; policy keeps it to one. */}}
{{- define "apps.metricsStack" -}}
{{- $enable := .Values.enable | default list -}}
{{- range list "kube-prometheus-stack" "victoria-metrics-k8s-stack" }}{{ if has . $enable }}{{ . }}{{ end }}{{ end -}}
{{- end -}}

{{/* Whether an installed entry renders its monitor (ADR 68): a stack is on, and it is a default or added, and not removed. */}}
{{- define "apps.monitored" -}}
{{- $e := .entry -}}{{- $v := .root.Values -}}
{{- $m := $v.monitor | default dict -}}
{{- $on := or $e.monitorByDefault (has $e.name ($m.add | default list)) -}}
{{- if and $e.monitor (not $v.skipMonitors) (include "apps.metricsStack" .root) $on (not (has $e.name ($m.remove | default list))) -}}
true
{{- else -}}
false
{{- end -}}
{{- end -}}

{{/* Whether the cluster collector runs (ADR 78): only when it has a backend to send to. */}}
{{- define "apps.otelCollector" -}}
{{- $e := .Values.enable | default list -}}
{{- if or (include "apps.metricsStack" .) (has "victoria-logs" $e) (has "victoria-traces" $e) -}}
true
{{- end -}}
{{- end -}}
