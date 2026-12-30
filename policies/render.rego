# Render-tier policies over one fixture's bundle (docs/spec/verification Verification.Render).
# input: {cluster, apps, repo: [cluster/ chart docs], roots: {layer root: [docs]},
# charts: {app: [docs]}, unstable: {app: [{kind, name}]}, platformClusterKinds}
package render

repo_url := "kubernetes-platform"

waves := {"bootstrap": {"0"}, "core": {"1", "2"}, "platform": {"3", "4"}}

projects := {"bootstrap": "core", "core": "core", "platform": "platform"}

# Namespaces that need host access on Talos (docs/spec/core, docs/spec/platform).
privileged := {"falco", "longhorn", "local-path-provisioner", "kubevirt", "cdi"}

catalog_apps contains a if {
	some a in input.apps
	not contains(a.spec.source.repoURL, repo_url)
}

deny contains sprintf("%s: targetRevision %q is not an exact version", [a.metadata.name, a.spec.source.targetRevision]) if {
	some a in catalog_apps
	not exact_version(a.spec.source)
}

exact_version(src) if regex.match(`^v?[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z]+([.-][0-9A-Za-z]+)*)?$`, src.targetRevision)

# A git source whose upstream publishes no releases may pin a full commit SHA.
exact_version(src) if {
	src.path
	regex.match(`^[0-9a-f]{40}$`, src.targetRevision)
}

deny contains sprintf("%s: sync-wave %v is not allowed for layer %s", [a.metadata.name, w, l]) if {
	some a in catalog_apps
	l := a.metadata.labels.layer
	w := object.get(a.metadata, ["annotations", "argocd.argoproj.io/sync-wave"], "missing")
	not w in waves[l]
}

deny contains sprintf("%s: AppProject %s, want %s", [a.metadata.name, a.spec.project, projects[a.metadata.labels.layer]]) if {
	some a in catalog_apps
	a.spec.project != projects[a.metadata.labels.layer]
}

sync_checks := {
	"automated prune": ["automated", "prune"],
	"automated selfHeal": ["automated", "selfHeal"],
	"retry": ["retry"],
}

deny contains sprintf("%s: syncPolicy is missing %s", [a.metadata.name, k]) if {
	some a in input.apps
	some k, path in sync_checks
	not object.get(a.spec.syncPolicy, path, false)
}

deny contains sprintf("%s: syncOptions is missing %s", [a.metadata.name, o]) if {
	some a in input.apps
	some o in {"CreateNamespace=true", "ServerSideApply=true"}
	not o in object.get(a.spec.syncPolicy, "syncOptions", [])
}

deny contains sprintf("%s: missing finalizer", [a.metadata.name]) if {
	some a in input.apps
	not "resources-finalizer.argocd.argoproj.io" in object.get(a.metadata, "finalizers", [])
}

deny contains sprintf("%s: baremetal namespace needs the privileged PSA label", [a.metadata.name]) if {
	input.cluster.provider == "baremetal"
	some a in input.apps
	a.metadata.name in privileged
	object.get(a.spec.syncPolicy, ["managedNamespaceMetadata", "labels", "pod-security.kubernetes.io/enforce"], "") != "privileged"
}

deny contains sprintf("%s: ServiceAccount %s has an IRSA role annotation; use Pod Identity", [name, d.metadata.name]) if {
	input.cluster.provider == "eks"
	some name, docs in input.charts
	some d in docs
	d.kind == "ServiceAccount"
	object.get(d.metadata, ["annotations", "eks.amazonaws.com/role-arn"], "") != ""
}

has_data(d) if {
	some k in {"data", "stringData"}
	is_object(d[k])
	count(d[k]) > 0
}

deny contains sprintf("the cluster/ chart renders Secret %s with inline data", [d.metadata.name]) if {
	some d in input.repo
	d.kind == "Secret"
	has_data(d)
}

ignored(a, r) if {
	some ig in object.get(a.spec, "ignoreDifferences", [])
	ig.kind == r.kind
	ig.name == r.name
}

# input.unstable lists resources that differ between two renders of the same chart
# (generated certs, keys, caBundles); unignored, the Application never reports Synced.
deny contains sprintf(
	"%s: %s %s changes on every render and needs ignoreDifferences, or the Application never reports Synced",
	[name, r.kind, r.name],
) if {
	some name, rs in object.get(input, "unstable", {})
	some r in rs
	not r.hook # Argo CD runs hooks but leaves them out of sync status.
	some a in input.apps
	a.metadata.name == name
	not ignored(a, r)
}

deny contains sprintf("%s: renders Gateway API CRD %s; only envoy-gateway may", [name, d.metadata.name]) if {
	some name, docs in input.charts
	name != "envoy-gateway"
	some d in docs
	d.kind == "CustomResourceDefinition"
	d.spec.group == "gateway.networking.k8s.io"
}

builtin_cluster_kinds := {
	"Namespace", "ClusterRole", "ClusterRoleBinding", "CustomResourceDefinition", "APIService",
	"MutatingWebhookConfiguration", "ValidatingWebhookConfiguration", "PriorityClass", "StorageClass",
	"PersistentVolume", "CSIDriver", "IngressClass", "RuntimeClass", "ValidatingAdmissionPolicy",
	"ValidatingAdmissionPolicyBinding", "PodSecurityPolicy",
}

crd_cluster_kinds contains [d.spec.group, d.spec.names.kind] if {
	some docs in input.charts
	some d in docs
	d.kind == "CustomResourceDefinition"
	d.spec.scope == "Cluster"
}

group_of(d) := g if {
	contains(d.apiVersion, "/")
	g := split(d.apiVersion, "/")[0]
} else := ""

cluster_scoped(d) if d.kind in builtin_cluster_kinds

cluster_scoped(d) if [group_of(d), d.kind] in crd_cluster_kinds

allowed_platform(d) if {
	some k in input.platformClusterKinds
	k.kind == d.kind
	k.group == group_of(d)
}

allowed_platform(d) if {
	some k in input.platformClusterKinds
	k.kind == d.kind
	k.group == "*"
}

# Every object an Application renders, from a catalog chart or, for a layer root, from the cluster/ chart.
objects_of(name) := [o |
	some d in array.concat(object.get(input.charts, name, []), object.get(object.get(input, "roots", {}), name, []))
	some o in object.get(d, "items", [d])
]

projects_by_name[p.metadata.name] := p if {
	some p in input.repo
	p.kind == "AppProject"
}

deny contains sprintf("%s: AppProject %s is not rendered", [a.metadata.name, a.spec.project]) if {
	some a in input.apps
	not projects_by_name[a.spec.project]
}

# Without this, a bundle that lost its roots would pass unchecked.
deny contains sprintf("%s: its objects are missing from input.roots", [a.metadata.name]) if {
	some a in input.apps
	startswith(a.metadata.name, "root-")
	not input.roots[a.metadata.name]
}

sources_of(a) := object.get(a.spec, "sources", [object.get(a.spec, "source", {})])

deny contains sprintf("%s: reads %s, which AppProject %s does not list", [a.metadata.name, src.repoURL, a.spec.project]) if {
	some a in input.apps
	some src in sources_of(a)
	allowed := {r | some r in projects_by_name[a.spec.project].spec.sourceRepos}
	count({src.repoURL, "*"} & allowed) == 0
}

deny contains sprintf("%s: deploys to namespace %s, which AppProject %s does not list", [a.metadata.name, ns, a.spec.project]) if {
	some a in input.apps
	ns := a.spec.destination.namespace
	count({ns, "*"} & project_namespaces[a.spec.project]) == 0
}

project_namespaces[name] := {d.namespace | some d in p.spec.destinations} if some name, p in projects_by_name

# Argo CD fails the whole sync over one such object, and never prunes it.
deny contains sprintf(
	"%s: renders %s/%s into namespace %s, which AppProject %s does not list",
	[a.metadata.name, d.kind, d.metadata.name, ns, a.spec.project],
) if {
	some a in input.apps
	some d in objects_of(a.metadata.name)
	not cluster_scoped(d)
	ns := d.metadata.namespace
	count({ns, "*"} & project_namespaces[a.spec.project]) == 0
}

deny contains sprintf("%s: platform AppProject does not allow cluster-scoped %s/%s", [name, group_of(d), d.kind]) if {
	some a in input.apps
	a.spec.project == "platform"
	name := a.metadata.name
	some d in objects_of(name)
	cluster_scoped(d)
	not allowed_platform(d)
}

# Pod Security baseline (docs/spec/security): host access only in privileged namespaces.
baseline_caps := {
	"AUDIT_WRITE", "CHOWN", "DAC_OVERRIDE", "FOWNER", "FSETID", "KILL", "MKNOD",
	"NET_BIND_SERVICE", "SETFCAP", "SETGID", "SETPCAP", "SETUID", "SYS_CHROOT",
}

pod_spec(d) := d.spec if d.kind == "Pod"

pod_spec(d) := d.spec.template.spec if d.kind in {"Deployment", "StatefulSet", "DaemonSet", "ReplicaSet", "Job"}

pod_spec(d) := d.spec.jobTemplate.spec.template.spec if d.kind == "CronJob"

containers(spec) := array.concat(object.get(spec, "initContainers", []), object.get(spec, "containers", []))

host_access(spec) := (({"privileged" |
	some c in containers(spec)
	c.securityContext.privileged
} | {f |
	some f in {"hostNetwork", "hostPID", "hostIPC"}
	spec[f]
}) | ({"hostPath" |
	some v in object.get(spec, "volumes", [])
	v.hostPath
} | {"hostPort" |
	some c in containers(spec)
	some p in object.get(c, "ports", [])
	p.hostPort
})) | {sprintf("capability %s", [cap]) |
	some c in containers(spec)
	some cap in object.get(c, ["securityContext", "capabilities", "add"], [])
	not cap in baseline_caps
}

deny contains sprintf("%s: %s %s uses %s in baseline namespace %s", [a.metadata.name, d.kind, d.metadata.name, h, ns]) if {
	some a in catalog_apps
	some d in input.charts[a.metadata.name]
	ns := object.get(d.metadata, "namespace", a.spec.destination.namespace)
	not ns in object.get(input, "privilegedNamespaces", [])
	some h in host_access(pod_spec(d))
}

# Every image is pinned by tag or digest, and never to `latest` (docs/spec/security).
image_tag(image) := t if {
	not contains(image, "@")
	parts := split(image, "/")
	last := parts[count(parts) - 1]
	contains(last, ":")
	t := split(last, ":")[1]
}

unpinned(image) if {
	not contains(image, "@")
	not image_tag(image)
}

unpinned(image) if image_tag(image) == "latest"

deny contains sprintf("%s: %s %s uses unpinned image %s", [a.metadata.name, d.kind, d.metadata.name, c.image]) if {
	some a in catalog_apps
	some d in input.charts[a.metadata.name]
	some c in containers(pod_spec(d))
	unpinned(c.image)
}

# A monitored Application must render its monitor, so a renamed chart value fails CI (ADR 68).
deny contains sprintf("%s: monitored but renders no ServiceMonitor, PodMonitor, or PrometheusRule", [a.metadata.name]) if {
	some a in catalog_apps
	a.metadata.labels.monitored == "true"
	not has_monitor(a.metadata.name)
}

has_monitor(name) if {
	some d in object.get(input.charts, name, [])

	# PrometheusRule: rook-ceph-cluster's operator creates its ServiceMonitors at runtime.
	d.kind in {"ServiceMonitor", "PodMonitor", "PrometheusRule"}
}

# The API server rejects label values over 63 characters; kubeconform's schemas don't check length.
deny contains sprintf("%s: %s %s label %s=%q is longer than 63 characters", [name, d.kind, d.metadata.name, k, v]) if {
	some name, docs in input.charts
	some d in docs
	some k, v in pod_labels(d)
	count(sprintf("%v", [v])) > 63
}

pod_labels(d) := object.union_n([
	object.get(d, ["metadata", "labels"], {}),
	object.get(d, ["spec", "template", "metadata", "labels"], {}),
	job_name_label(d),
])

# The API server labels a Job's pods with the Job's name.
job_name_label(d) := {"job-name": d.metadata.name} if d.kind == "Job"

job_name_label(d) := {} if d.kind != "Job"

# Workloads whose chart has no value for pod labels, by Application or Application/workload (PlatformLabels).
# Remove one once its chart gets such a value, and name the value in the entry's labelValues.
unlabelled := {
	"argocd-agent", "cdi", "kubevirt", "longhorn", "openeverest",
	"openeverest-provider-cloudnative-pg/openeverest-provider-cloudnative-pg-preflight",
	"rook/ceph-csi-controller-manager",
}

workloads contains {"app": name, "doc": d, "template": pod_template(d)} if {
	some name, docs in input.charts
	some d in docs
	d.kind in {"Deployment", "StatefulSet", "DaemonSet", "Job", "CronJob"}
}

pod_template(d) := d.spec.template if d.kind != "CronJob"

pod_template(d) := d.spec.jobTemplate.spec.template if d.kind == "CronJob"

# The labels an Application passes on; the others describe only the Application.
passed_on(name) := object.remove(a.metadata.labels, {"layer", "monitored"}) if {
	some a in input.apps
	a.metadata.name == name
}

deny contains sprintf("%s: %s %s has pods without the label %s=%s", [w.app, w.doc.kind, w.doc.metadata.name, k, v]) if {
	some w in workloads
	count({w.app, sprintf("%s/%s", [w.app, w.doc.metadata.name])} & unlabelled) == 0
	some k, v in passed_on(w.app)
	object.get(w.template, ["metadata", "labels", k], "") != v
}

# Kubernetes rejects a change to either field, so the next label change would fail the sync.
deny contains sprintf("%s: %s %s has the label %s in a field that can't change", [w.app, w.doc.kind, w.doc.metadata.name, k]) if {
	some w in workloads
	some k, _ in passed_on(w.app)
	some labels in immutable_labels(w.doc)
	k in object.keys(labels)
}

immutable_labels(d) := array.concat(
	[object.get(d, ["spec", "selector", "matchLabels"], {})],
	[object.get(t, ["metadata", "labels"], {}) | some t in object.get(d, ["spec", "volumeClaimTemplates"], [])],
)

# A cluster label with such a key would cut the pods off from what selects them. Some charts, such as velero, also
# select by the pod labels they're given, which always match.
deny contains sprintf("%s: %s %s selects pods by %s; add it to reservedLabels", [name, d.kind, d.metadata.name, k]) if {
	some name, docs in input.charts
	some d in docs
	some k in (object.keys(pod_selector(d)) - {k | some k, _ in passed_on(name)})
	not contains(k, "/")
	not k in input.reservedLabels
}

pod_selector(d) := object.get(d, ["spec", "selector"], {}) if d.kind == "Service"

pod_selector(d) := object.get(d, ["spec", "selector", "matchLabels"], {}) if {
	d.kind in {"Deployment", "StatefulSet", "DaemonSet", "PodDisruptionBudget", "PodMonitor"}
}

pod_selector(d) := object.get(d, ["spec", "podSelector", "matchLabels"], {}) if d.kind == "NetworkPolicy"

# A cluster label with such a key would replace the chart's, or render twice.
deny contains sprintf("%s: %s %s sets the label %s; add it to reservedLabels", [name, d.kind, d.metadata.name, k]) if {
	some name, docs in input.charts
	some d in docs
	some k in (own_label_keys(d) - {k | some k, _ in passed_on(name)})
	not contains(k, "/")
	not k in input.reservedLabels
}

own_label_keys(d) := object.keys(object.get(d.metadata, "labels", {})) | pod_label_keys(d)

pod_label_keys(d) := object.keys(object.get(pod_template(d), ["metadata", "labels"], {})) if {
	d.kind in {"Deployment", "StatefulSet", "DaemonSet", "Job", "CronJob"}
} else := set()
