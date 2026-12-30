{{/* Fails the render on values that would drop running components: a clean render makes Argo CD prune them (ADR 83). */}}
{{- define "apps.checkValues" -}}
{{- $v := .Values -}}
{{- $gone := list -}}
{{- range $key, $instead := $v.replacedKeys -}}
{{- if hasKey $v $key }}{{ $gone = append $gone (printf "%s is gone: %s" $key $instead) }}{{ end -}}
{{- end -}}
{{- with $gone }}{{ fail (join "; " .) }}{{ end -}}
{{- $known := concat $v.clusterKeys $v.chartKeys (list "global") -}}
{{- range $key, $_ := $v -}}
{{- if not (has $key $known) }}{{ fail (printf "unknown key: %s; allowed: %s" $key (join ", " $v.clusterKeys)) }}{{ end -}}
{{- end -}}
{{- $providers := list "eks" "baremetal" "doks" -}}
{{- if not (has $v.provider $providers) }}{{ fail (printf "provider must be one of %v, got %q" $providers (toString $v.provider)) }}{{ end -}}
{{- if not (kindIs "map" $v.components) -}}
{{- fail "components must be a mapping from component names to their settings; write {} for none" -}}
{{- end -}}
{{- $entries := dict -}}
{{- range $v.catalog }}{{ $_ := set $entries .name . }}{{ end -}}
{{- range $name, $c := $v.components -}}
{{- $e := get $entries $name -}}
{{- if not $e -}}
{{- fail (printf "components.%s is not in the catalog; docs/catalog.md lists every component" $name) -}}
{{- end -}}
{{- if not (kindIs "map" $c) -}}
{{- fail (printf "components.%s must be a mapping; write {} when there is nothing to set" $name) -}}
{{- end -}}
{{- if and $e.follows (or (hasKey $c "version") (hasKey $c "monitor") (hasKey $c "labels") (not (hasKey $c "values"))) -}}
{{- fail (printf "components.%s takes only values; set version, monitor, and labels on components.%s" $name $e.follows) -}}
{{- end -}}
{{- if not (or $e.optIn (hasKey $c "version") (hasKey $c "monitor") (hasKey $c "values") (hasKey $c "labels")) -}}
{{- fail (printf "components.%s changes nothing, because it isn't opt-in; set its version, monitor, values, or labels, or remove it" $name) -}}
{{- end -}}
{{- if hasKey $c "labels" }}{{ include "apps.checkLabels" (dict "labels" $c.labels "at" (printf "components.%s.labels" $name) "root" $) }}{{ end -}}
{{- if hasKey $c "values" -}}
{{- if $e.kustomize }}{{ fail (printf "components.%s takes no values, because it isn't a Helm chart" $name) }}{{ end -}}
{{- if not (kindIs "map" $c.values) }}{{ fail (printf "components.%s.values must be a mapping of the chart's values" $name) }}{{ end -}}
{{- end -}}
{{- if hasKey $c "version" -}}
{{- $exact := regexMatch "^v?[0-9]+\\.[0-9]+\\.[0-9]+(-[0-9A-Za-z]+([.-][0-9A-Za-z]+)*)?$" (toString $c.version) -}}
{{- $commit := and $e.path (regexMatch "^[0-9a-f]{40}$" (toString $c.version)) -}}
{{- if not (or $exact $commit) -}}
{{- fail (printf "components.%s.version: %v is not an exact version, such as %s" $name $c.version $e.version) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- include "apps.checkLabels" (dict "labels" $v.labels "at" "labels" "root" $) -}}
{{- if not (kindIs "bool" $v.externalCni) }}{{ fail "externalCni must be true or false" }}{{ end -}}
{{- if and $v.externalCni (eq $v.provider "doks") -}}
{{- fail "externalCni is not allowed on doks; DigitalOcean manages the CNI there" -}}
{{- end -}}
{{- if and $v.externalCni (hasKey $v.components "zot") -}}
{{- fail "zot needs cilium, which gives it components.zot.ip; it can't be used with externalCni" -}}
{{- end -}}
{{- if ne $v.provider "doks" -}}
{{- if eq (hasKey $v.components "cilium") $v.externalCni -}}
{{- fail "eks and bare metal need exactly one CNI: cilium in components, or externalCni: true when the cluster brings its own" -}}
{{- end -}}
{{- end -}}
{{- if eq $v.provider "baremetal" -}}
{{- $storage := list -}}
{{- range list "longhorn" "rook" "local-path-provisioner" }}{{ if hasKey $v.components . }}{{ $storage = append $storage . }}{{ end }}{{ end -}}
{{- with $v.defaultStorageClass }}{{ $storage = append $storage . }}{{ end -}}
{{- if ne (len $storage) 1 -}}
{{- fail (printf "bare metal needs exactly one default storage: longhorn, rook, or local-path-provisioner in components, or defaultStorageClass; got %v" $storage) -}}
{{- end -}}
{{- end -}}
{{- range $v.catalog -}}
{{- if eq (include "apps.enabled" (dict "entry" . "root" $)) "true" -}}
{{- $set := (get $v.components .name | default dict).values | default dict -}}
{{- $name := .name -}}
{{- $required := get (.requiredValues | default dict) $v.provider | default list -}}
{{- range concat $required (.neverBlank | default list) -}}
{{- if or (has . $required) (hasKey $set .) -}}
{{- $val := get $set . -}}
{{- $blank := not $val -}}
{{- /* external-dns drops a zone of only spaces and dots, and then manages every zone. */ -}}
{{- range (kindIs "slice" $val | ternary $val (list $val)) }}{{ if or (not .) (regexMatch "^[\\s.]*$" (toString .)) }}{{ $blank = true }}{{ end }}{{ end -}}
{{- if $blank }}{{ fail (printf "components.%s.values needs %s on %s" $name . $v.provider) }}{{ end -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- if and (eq $v.provider "baremetal") (hasKey $v.components "cilium") -}}
{{- $pool := $v.components.cilium.lbIpPool -}}
{{- $v4 := "(25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])([.](25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])){3}/([12]?[0-9]|3[0-2])" -}}
{{- $cidr := printf "^(%s|[0-9a-fA-F]*:[0-9a-fA-F:.]*/(12[0-8]|1[01][0-9]|[1-9]?[0-9]))$" $v4 -}}
{{- $ok := and (kindIs "slice" $pool) (gt (len ($pool | default list)) 0) -}}
{{- if $ok }}{{ range $pool }}{{ if not (regexMatch $cidr (toString .)) }}{{ $ok = false }}{{ end }}{{ end }}{{ end -}}
{{- if not $ok }}{{ fail "components.cilium needs lbIpPool, a list of one or more CIDRs" }}{{ end -}}
{{- end -}}
{{- end -}}

{{/* Whether a catalog entry is installed: its provider, being listed or brought in by installWith when optIn, the entry it follows, and its `when` template. */}}
{{- define "apps.enabled" -}}
{{- $e := .entry -}}{{- $v := .root.Values -}}
{{- $ok := has $v.provider $e.providers -}}
{{- if $e.optIn -}}
{{- $asked := hasKey $v.components $e.name -}}
{{- range $v.catalog -}}
{{- if and (has .name ($e.installWith | default list)) (hasKey $v.components .name) (has $v.provider .providers) }}{{ $asked = true }}{{ end -}}
{{- end -}}
{{- $ok = and $ok $asked -}}
{{- end -}}
{{- if $e.follows -}}{{- $ok = and $ok (hasKey $v.components $e.follows) -}}{{- end -}}
{{- if and $ok $e.when -}}{{- $ok = eq (tpl $e.when .root | trim) "true" -}}{{- end -}}
{{- $ok -}}
{{- end -}}

{{/* apps.enabled for an entry by name. */}}
{{- define "apps.installed" -}}
{{- range .root.Values.catalog }}{{ if eq .name $.name }}{{ include "apps.enabled" (dict "entry" . "root" $.root) }}{{ end }}{{ end -}}
{{- end -}}

{{/* The version an entry runs: the cluster's, set on it or the entry it follows, or the catalog's (ADR 87). */}}
{{- define "apps.version" -}}
{{- $c := get .root.Values.components (.entry.follows | default .entry.name) | default dict -}}
{{- $c.version | default .entry.version -}}
{{- end -}}

{{/* Fails on labels Kubernetes would reject, or that would change which pods a chart selects (PlatformLabels). */}}
{{- define "apps.checkLabels" -}}
{{- if not (kindIs "map" .labels) }}{{ fail (printf "%s must be a mapping of label keys to strings" .at) }}{{ end -}}
{{- $name := "[A-Za-z0-9]([-A-Za-z0-9_.]{0,61}[A-Za-z0-9])?" -}}
{{- range $key, $val := .labels -}}
{{- if or (has $key $.root.Values.reservedLabels) (regexMatch "^([^/]*[.])?(kubernetes[.]io|k8s[.]io|helm[.]sh|argoproj[.]io)/" $key) -}}
{{- fail (printf "%s.%s is reserved: charts select pods by it, or this platform sets it" $.at $key) -}}
{{- end -}}
{{- if not (regexMatch (printf "^([a-z0-9]([-a-z0-9.]{0,251}[a-z0-9])?/)?%s$" $name) $key) }}{{ fail (printf "%s.%s is not a valid label key" $.at $key) }}{{ end -}}
{{- if not (and (kindIs "string" $val) (regexMatch (printf "^%s$" $name) (toString $val))) -}}
{{- fail (printf "%s.%s must be a string of up to 63 letters, digits, dashes, underscores, and dots, starting and ending with a letter or digit" $.at $key) -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/* The repo and path of the cluster's values file, dotted because a label value can't hold a slash. */}}
{{- define "apps.repoLabel" -}}
{{- with .Values.clusterValuesFile -}}
{{- $url := ($.Values.valuesRepo | default dict).url | default $.Values.gitRepo -}}
{{- $path := regexReplaceAll "[^A-Za-z0-9._-]" (printf "%s.%s" (base $url | trimSuffix ".git") (replace "/" "." .)) "-" -}}
{{- if gt (len $path) 63 }}{{ $path = regexReplaceAll "^[^.]*[.]" (trunc -63 $path) "" }}{{ end -}}
{{- trimAll "._-" $path -}}
{{- end -}}
{{- end -}}

{{/* Labels for everything installed (PlatformLabels): the defaults, the cluster's, then the entry's own.
     Takes root, and optionally category and entry. */}}
{{- define "apps.labels" -}}
{{- $v := .root.Values -}}
{{- $labels := dict "tier" "infra" "provisioner" "argocd" -}}
{{- with .category }}{{ $_ := set $labels "category" . }}{{ end -}}
{{- with include "apps.repoLabel" .root }}{{ $_ := set $labels "repo" . }}{{ end -}}
{{- $labels = mergeOverwrite $labels (deepCopy $v.labels) -}}
{{- with .entry -}}
{{- $labels = mergeOverwrite $labels (deepCopy ((get $v.components (.follows | default .name) | default dict).labels | default dict)) -}}
{{- end -}}
{{- toYaml $labels -}}
{{- end -}}

{{/* A namespace's category: only when every entry that deploys into it has the same one, installed or not, so
     Applications that share a namespace never disagree. */}}
{{- define "apps.namespaceCategory" -}}
{{- $found := list -}}
{{- range .root.Values.catalog }}{{ if eq .namespace $.ns }}{{ $found = append $found .category | uniq }}{{ end }}{{ end -}}
{{- if eq (len $found) 1 }}{{ first $found }}{{ end -}}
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

{{/* Namespaces each layer's AppProject allows: {layer: [ns]} for every entry the provider has, installed or not.
     Argo CD deletes nothing in a namespace the project doesn't list, so a removed component's has to stay. */}}
{{- define "apps.projectNamespaces" -}}
{{- $out := dict "bootstrap" (list) "core" (list) "platform" (list) -}}
{{- range .Values.catalog -}}
{{- if has $.Values.provider .providers -}}
{{- $_ := set $out .layer (concat (get $out .layer) (list .namespace) (.extraNamespaces | default list) | uniq) -}}
{{- end -}}
{{- end -}}
{{- range $layer, $names := .Values.removedNamespaces }}{{ $_ := set $out $layer (concat (get $out $layer) $names | uniq) }}{{ end -}}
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
{{- range list "kube-prometheus-stack" "victoria-metrics-k8s-stack" }}{{ if hasKey $.Values.components . }}{{ . }}{{ end }}{{ end -}}
{{- end -}}

{{/* Whether an installed entry renders its monitor (ADR 68): a stack is on, and the cluster's `monitor` or the catalog's default says so. */}}
{{- define "apps.monitored" -}}
{{- $e := .entry -}}{{- $v := .root.Values -}}
{{- $c := get $v.components ($e.follows | default $e.name) | default dict -}}
{{- $on := $e.monitorByDefault -}}
{{- if hasKey $c "monitor" }}{{ $on = $c.monitor }}{{ end -}}
{{- if and $e.monitor (not $v.skipMonitors) (include "apps.metricsStack" .root) $on -}}
true
{{- else -}}
false
{{- end -}}
{{- end -}}

{{/* Whether the cluster collector runs (ADR 78): only when it has a backend to send to. */}}
{{- define "apps.otelCollector" -}}
{{- $c := .Values.components -}}
{{- if or (include "apps.metricsStack" .) (hasKey $c "victoria-logs") (hasKey $c "victoria-traces") -}}
true
{{- end -}}
{{- end -}}
