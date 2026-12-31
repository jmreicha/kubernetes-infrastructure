package values_test

import data.values

base_eks := {
	"clusterName": "a", "provider": "eks",
	"secretRefs": {
		"onepasswordCredentials": "op://v/i/creds", "onepasswordToken": "op://v/i/token",
	},
	"components": required_components.eks,
}

# What each provider's clusters have to list.
required_components := {
	"eks": {
		"cilium": {"values": {"k8sServiceHost": "x.eks.amazonaws.com"}},
		"aws-load-balancer-controller": {"values": {"region": "us-west-2", "vpcId": "vpc-1"}},
	},
	"baremetal": {"cilium": {"lbIpPool": ["10.0.0.0/28"]}},
	"doks": {},
}

base_bm := object.union(object.remove(base_eks, ["components"]), {
	"provider": "baremetal",
	"components": object.union(required_components.baremetal, {"longhorn": {}}),
})

test_valid_eks_passes if count(values.deny) == 0 with data.catalog as catalog with input as base_eks

test_valid_baremetal_passes if count(values.deny) == 0 with data.catalog as catalog with input as base_bm

test_missing_provider_denied if {
	values.deny["missing required key: provider"] with data.catalog as catalog with input as object.remove(base_eks, ["provider"])
}

test_unknown_provider_denied if {
	some m in values.deny with data.catalog as catalog with input as object.union(base_eks, {"provider": "gke"})
	contains(m, "provider")
}

test_eks_requires_its_chart_values if {
	every m, path in {
		"components.cilium.values needs k8sServiceHost on eks": "components/cilium/values/k8sServiceHost",
		"components.aws-load-balancer-controller.values needs region on eks": "components/aws-load-balancer-controller/values/region",
		"components.aws-load-balancer-controller.values needs vpcId on eks": "components/aws-load-balancer-controller/values/vpcId",
	} {
		values.deny[m] with data.catalog as catalog with input as json.remove(base_eks, [path])
		values.deny[m] with data.catalog as catalog with input as json.patch(base_eks, [{"op": "replace", "path": path, "value": ""}])
	}
}

test_a_defaulted_value_cannot_be_blank if {
	every blank in [null, "", false, {}] {
		values.deny["components.cilium.values needs k8sServiceHost on baremetal"] with data.catalog as catalog
			with input as object.union(base_bm, {"components": {"cilium": {"values": {"k8sServiceHost": blank}}}})
		values.deny["components.cilium.values needs k8sServicePort on eks"] with data.catalog as catalog
			with input as object.union(base_eks, {"components": {"cilium": {"values": {"k8sServicePort": blank}}}})
	}
}

test_an_unlisted_required_component_denied if {
	values.deny["components.aws-load-balancer-controller.values needs vpcId on eks"] with data.catalog as catalog
		with input as json.remove(base_eks, ["components/aws-load-balancer-controller"])
}

test_baremetal_requires_lb_pool if {
	values.deny["components.cilium needs lbIpPool, a list of one or more CIDRs"] with data.catalog as catalog
		with input as json.remove(base_bm, ["components/cilium/lbIpPool"])
	every bad in ["10.0.0.0/28", [], [5]] {
		values.deny["components.cilium.lbIpPool must be a list of one or more CIDRs"] with data.catalog as catalog
			with input as json.patch(base_bm, [{"op": "replace", "path": "components/cilium/lbIpPool", "value": bad}])
	}
}

test_lb_pool_is_only_for_baremetal if {
	some m in values.deny with data.catalog as catalog
		with input as with_components(base_eks, {"cilium": {"lbIpPool": ["10.0.0.0/28"]}})
	startswith(m, "components.cilium: unknown key lbIpPool")
}

test_external_dns_requires_zones if {
	every base in [base_eks, base_bm, base_doks] {
		every c in [{}, {"values": {}}, {"values": {"domainFilters": []}}, {"values": {"domainFilters": [""]}}, {"values": {"domainFilters": [null]}}, {"values": {"domainFilters": [" "]}}, {"values": {"domainFilters": ["."]}}] {
			values.deny[sprintf("components.external-dns.values needs domainFilters on %s", [base.provider])] with data.catalog as catalog
				with input as object.union(base, {"components": {"external-dns": c}})
		}
		count(values.deny) == 0 with data.catalog as catalog
			with input as object.union(base, {"components": {"external-dns": {"values": {"domainFilters": ["example.com"]}}}})
	}
}

test_unknown_key_denied if {
	values.deny["unknown key: color"] with data.catalog as catalog with data.replacedKeys as {} with input as object.union(base_eks, {"color": "red"})
}

test_secret_ref_must_be_op if {
	some m in values.deny with data.catalog as catalog with input as object.union(base_eks, {"secretRefs": object.union(base_eks.secretRefs, {"onepasswordToken": "hunter2"})})
	contains(m, "op://")
}

# Add-on Secrets come from the cluster's config folder (ConfigSecrets), never secretRefs.
test_add_on_secret_refs_denied if {
	every k in ["kargoAdminPasswordHash", "cloudflareApiToken", "grafanaAdminPassword", "veleroRepoPassword", "argocdAgentCa", "githubToken"] {
		values.deny[sprintf("unknown key: secretRefs.%s", [k])] with data.catalog as catalog
			with input as object.union(base_eks, {"secretRefs": object.union(base_eks.secretRefs, {k: "op://v/i/f"})})
	}
}

any_starts_with(messages, prefix) if {
	some m in messages
	startswith(m, prefix)
}

# The base cluster with these components beside the ones its provider requires.
with_components(base, c) := object.union(object.remove(base, ["components"]), {"components": object.union(required_components[base.provider], c)})

external_cni(base) := object.union(object.remove(base, ["components"]), {
	"components": object.remove(base.components, ["cilium"]),
	"externalCni": true,
})

test_no_cni_denied if {
	every base in [base_eks, base_bm] {
		values.deny["eks and bare metal need exactly one CNI: cilium in components, or externalCni: true when the cluster brings its own"] with data.catalog as catalog
			with input as object.union(object.remove(base, ["components"]), {"components": object.remove(base.components, ["cilium"])})
	}
}

test_both_cnis_denied if {
	values.deny["eks and bare metal need exactly one CNI: cilium in components, or externalCni: true when the cluster brings its own"] with data.catalog as catalog with input as object.union(base_eks, {"externalCni": true})
}

test_external_cni_needs_none_of_ciliums_settings if {
	every base in [base_eks, base_bm] {
		count(values.deny) == 0 with data.catalog as catalog with input as external_cni(base)
	}
}

test_external_cni_false_is_no_choice if {
	values.deny["eks and bare metal need exactly one CNI: cilium in components, or externalCni: true when the cluster brings its own"] with data.catalog as catalog with input as object.union(external_cni(base_bm), {"externalCni": false})
}

test_external_cni_must_be_boolean if {
	values.deny["wrong type for externalCni: expected boolean"] with data.catalog as catalog
		with input as object.union(external_cni(base_bm), {"externalCni": "calico"})
}

test_zot_without_cilium_denied if {
	external := external_cni(base_bm)
	some m in values.deny with data.catalog as catalog
		with input as object.union(external, {"components": object.union(external.components, {"zot": {"ip": "10.0.0.5"}})})
	contains(m, "zot")
}

test_replaced_keys_denied_with_guidance if {
	every key in ["disable", "enable", "velero"] {
		every v in [["longhorn"], [], null] {
			d := values.deny with data.catalog as catalog with data.replacedKeys as {"disable": "x", "enable": "y", "velero": "z"} with input as object.union(base_eks, {key: v})
			any_starts_with(d, sprintf("%s is gone: ", [key]))
			not sprintf("unknown key: %s", [key]) in d
		}
	}
}

test_unknown_component_denied if {
	values.deny["components.nope is not in the catalog; docs/catalog.md lists every component"] with data.catalog as catalog with input as with_components(base_eks, {"nope": {}})
}

test_component_must_be_a_mapping if {
	every v in [null, true, "x", []] {
		values.deny["components.kargo must be a mapping; write {} when there is nothing to set"] with data.catalog as catalog with input as with_components(base_eks, {"kargo": v})
	}
}

test_components_must_be_a_mapping if {
	every v in [null, ["kargo"]] {
		values.deny["wrong type for components: expected object"] with data.catalog as catalog with input as object.union(object.remove(base_eks, ["components"]), {"components": v})
	}
}

test_always_installed_component_needs_a_change if {
	values.deny["components.cert-manager changes nothing, because it isn't opt-in; set its version, monitor, values, or labels, or remove it"] with data.catalog as catalog
		with input as with_components(base_eks, {"cert-manager": {}})
}

test_always_installed_component_can_be_changed if {
	every c in [{"version": "v1.2.3"}, {"monitor": false}, {"values": {"a": {"b": null}}}, {"labels": {"owner": "x"}}] {
		count(values.deny) == 0 with data.catalog as catalog with input as with_components(base_eks, {"cert-manager": c})
	}
}

test_following_component_takes_no_version_or_monitor if {
	every c in [{"version": "v1.2.3"}, {"monitor": true}, {"labels": {"owner": "x"}}, {}] {
		values.deny["components.rook-ceph-cluster takes only values; set version, monitor, and labels on components.rook"] with data.catalog as catalog
			with input as with_components(base_bm, {"rook": {}, "rook-ceph-cluster": c})
	}
}

test_following_component_takes_values if {
	count(values.deny) == 0 with data.catalog as catalog with input as with_components(base_bm, {"rook": {}, "rook-ceph-cluster": {"values": {"a": 1}}})
}

test_values_must_be_a_mapping if {
	every v in [null, [], "a"] {
		values.deny["components.kargo.values must be a mapping of the chart's values"] with data.catalog as catalog with input as with_components(base_eks, {"kargo": {"values": v}})
	}
}

test_values_need_a_helm_chart if {
	values.deny["components.templates takes no values, because it isn't a Helm chart"] with data.catalog as catalog
		with input as with_components(base_eks, {"templates": {"values": {}}})
}

test_exact_versions_pass if {
	every v in ["1.2.3", "v1.2.3", "2.0.0-alpha.2"] {
		count(values.deny) == 0 with data.catalog as catalog with input as with_components(base_eks, {"kargo": {"version": v}})
	}
}

commit := "0123456789abcdef0123456789abcdef01234567"

test_inexact_versions_denied if {
	every v in ["1.x", "main", "latest", "1.2", ">=1.2.3", "", 1.2, null, commit, "1.2.3-", "1.2.x-alpha.1"] {
		d := values.deny with data.catalog as catalog with input as with_components(base_eks, {"kargo": {"version": v}})
		any_starts_with(d, "components.kargo.version: ")
	}
}

test_commit_passes_for_a_git_source if {
	count(values.deny) == 0 with data.catalog as catalog with input as with_components(base_bm, {"local-path-provisioner": {"version": commit}})
}

test_unknown_component_key_denied if {
	values.deny["components.kargo: unknown key replicas; allowed: [\"labels\", \"monitor\", \"values\", \"version\"]"] with data.catalog as catalog with input as with_components(base_eks, {"kargo": {"replicas": 2}})
}

test_each_storage_choice_passes if {
	every s in ["longhorn", "local-path-provisioner", "rook"] {
		count(values.deny) == 0 with data.catalog as catalog with input as with_components(base_bm, {s: {}})
	}
}

one_storage := concat(" ", [
	"bare metal needs exactly one default storage: longhorn, rook, or local-path-provisioner in components,",
	"or defaultStorageClass; got",
])

test_no_storage_denied_naming_the_choices if {
	every inp in [object.remove(base_bm, ["components"]), with_components(base_bm, {"kargo": {}}), object.union(with_components(base_bm, {}), {"defaultStorageClass": ""})] {
		values.deny[concat(" ", [one_storage, "[]"])] with data.catalog as catalog with input as inp
	}
}

test_two_storage_choices_denied if {
	every got, inp in {
		`["longhorn", "rook"]`: with_components(base_bm, {"longhorn": {}, "rook": {}}),
		`["local-path-provisioner", "rook"]`: with_components(base_bm, {"rook": {}, "local-path-provisioner": {}}),
		`["local-path-provisioner", "longhorn"]`: with_components(base_bm, {"longhorn": {}, "local-path-provisioner": {}}),
		`["defaultStorageClass", "longhorn"]`: object.union(base_bm, {"defaultStorageClass": "nfs"}),
	} {
		msg := concat(" ", [one_storage, got])
		values.deny[msg] with data.catalog as catalog with input as inp
	}
}

test_default_sc_on_eks_denied if {
	some m in values.deny with data.catalog as catalog with input as object.union(base_eks, {"defaultStorageClass": "gp2"})
	contains(m, "defaultStorageClass")
}

test_byo_storage_passes if {
	count(values.deny) == 0 with data.catalog as catalog with input as object.union(with_components(base_bm, {}), {"defaultStorageClass": "nfs"})
}

test_storage_on_eks_has_no_effect if {
	count(values.deny) == 0 with data.catalog as catalog with input as with_components(base_eks, {"rook": {}, "longhorn": {}})
}

test_cdi_requires_kubevirt if {
	some m in values.deny with data.catalog as catalog with input as with_components(base_bm, {"longhorn": {}, "cdi": {}})
	contains(m, "kubevirt")
}

test_cdi_with_kubevirt_passes if {
	count(values.deny) == 0 with data.catalog as catalog with input as with_components(base_bm, {"longhorn": {}, "cdi": {}, "kubevirt": {}})
}

test_cdi_on_eks_has_no_effect if {
	count(values.deny) == 0 with data.catalog as catalog with input as with_components(base_eks, {"cdi": {}})
}

test_wrong_type_denied if {
	some m in values.deny with data.catalog as catalog with input as object.union(base_eks, {"gitRevision": 5})
	contains(m, "gitRevision")
}

opt_in(name) := {"name": name, "version": "1.0.0", "optIn": true}

on_baremetal(name) := object.union(opt_in(name), {"providers": ["baremetal"]})

catalog := array.concat(
	[opt_in(n) | some n in [
		"kargo", "longhorn", "authentik", "keycloak", "oauth2-proxy", "arc", "velero",
		"argocd-agent", "kube-prometheus-stack", "victoria-metrics-k8s-stack",
	]],
	[
		on_baremetal("kubevirt"), on_baremetal("cdi"), on_baremetal("zot"), on_baremetal("csi-driver-nfs"),
		on_baremetal("democratic-csi"), on_baremetal("rook"), on_baremetal("truenas-csi"),
		object.union(on_baremetal("local-path-provisioner"), {"path": "deploy/chart"}),
		object.union(opt_in("keda"), {"monitor": "x: 1"}),
		object.union(opt_in("cilium"), {"providers": ["eks", "baremetal"], "requiredValues": {"eks": ["k8sServiceHost"]}, "neverBlank": ["k8sServiceHost", "k8sServicePort"]}),
		object.union(opt_in("external-dns"), {"requiredValues": {p: ["domainFilters"] | some p in ["eks", "baremetal", "doks"]}}),
		{"name": "aws-load-balancer-controller", "version": "1.0.0", "providers": ["eks"], "requiredValues": {"eks": ["region", "vpcId"]}},
		{"name": "templates", "version": "v1.0.0", "path": "library", "kustomize": true},
		{"name": "cert-manager", "version": "v1.0.0", "monitor": "x: 1"},
		{"name": "rook-ceph-cluster", "version": "1.0.0", "providers": ["baremetal"], "follows": "rook", "monitor": "x: 1"},
	],
)

base_doks := object.union(object.remove(base_eks, ["components"]), {"provider": "doks", "components": {}})

test_valid_doks_passes if count(values.deny) == 0 with data.catalog as catalog with input as base_doks

test_external_cni_on_doks_denied if {
	values.deny["externalCni is not allowed on doks; DigitalOcean manages the CNI there"] with data.catalog as catalog
		with input as object.union(base_doks, {"externalCni": true})
}

# A valid entry for every component that takes settings.
configured := {
	"argocd-agent": {"principalAddress": "agent.hub.example.com", "principalPort": 443},
	"arc": {"githubConfigUrl": "https://github.com/example"},
	"authentik": {"postgresHost": "db"},
	"csi-driver-nfs": {"server": "nas", "share": "/export"},
	"democratic-csi": {"driver": "freenas-api-iscsi"},
	"keycloak": {"postgresHost": "db", "postgresPort": 25060},
	"oauth2-proxy": {"issuerUrl": "https://auth.example.com/"},
	"truenas-csi": {"url": "wss://nas.example.com", "pool": "tank"},
	"velero": {"bucket": "b", "region": "us-west-2"},
	"zot": {"ip": "10.0.0.5"},
}

test_configured_components_pass if {
	count(values.deny) == 0 with data.catalog as catalog with input as with_components(base_bm, object.union(configured, {"longhorn": {}}))
}

# The driver only speaks the WebSocket API, and ws:// would send the API key in the clear.
test_truenas_url_must_be_wss if {
	every u in ["https://nas.example.com", "ws://nas.example.com", "nas.example.com"] {
		d := values.deny with data.catalog as catalog
			with input as with_components(base_bm, {"longhorn": {}, "truenas-csi": {"url": u, "pool": "tank"}})
		"components.truenas-csi.url must be a wss URL" in d
	}
}

test_optional_settings_pass if {
	c := {"arc": {"githubConfigUrl": "x", "maxRunners": 3}, "velero": {"bucket": "b", "region": "r", "s3Url": "https://s3.example.com", "schedule": "0 3 * * *"}}
	count(values.deny) == 0 with data.catalog as catalog with input as with_components(base_eks, c)
}

test_each_component_needs_its_settings if {
	d := values.deny with data.catalog as catalog with input as with_components(base_bm, object.union({n: {} | some n, _ in configured}, {"longhorn": {}}))
	every m in [
		"argocd-agent needs principalAddress, a string", "argocd-agent needs principalPort, a number",
		"arc needs githubConfigUrl, a string", "authentik needs postgresHost, a string",
		"csi-driver-nfs needs server, a string", "csi-driver-nfs needs share, a string",
		"democratic-csi needs driver, a string", "keycloak needs postgresHost, a string",
		"oauth2-proxy needs issuerUrl, a string", "velero needs bucket, a string",
		"truenas-csi needs url, a wss URL", "truenas-csi needs pool, a string",
		"velero needs region, a string", "zot needs ip, a string",
	] {
		sprintf("components.%s", [m]) in d
	}
	count(d) == 14
}

test_settings_shape_checked if {
	every bad in [
		["arc", "maxRunners", "5"], ["keycloak", "postgresPort", "5432"], ["argocd-agent", "principalPort", "443"],
		["velero", "s3Url", "s3.example.com"], ["zot", "ip", 5], ["oauth2-proxy", "issuerUrl", ""],
	] {
		c := {bad[0]: object.union(configured[bad[0]], {bad[1]: bad[2]})}
		d := values.deny with data.catalog as catalog with input as with_components(base_eks, c)
		some m in d
		startswith(m, sprintf("components.%s.%s must be ", [bad[0], bad[1]]))
	}
}

test_misspelled_setting_denied if {
	some m in values.deny with data.catalog as catalog with input as with_components(base_eks, {"velero": object.union(configured.velero, {"buckett": "b"})})
	startswith(m, "components.velero: unknown key buckett")
}

test_settings_not_needed_where_not_offered if {
	count(values.deny) == 0 with data.catalog as catalog with input as with_components(base_eks, {"csi-driver-nfs": {}, "democratic-csi": {}})
}

test_zot_on_eks_denied if {
	some m in values.deny with data.catalog as catalog with input as with_components(base_eks, {"zot": configured.zot})
	contains(m, "ECR")
}

test_both_metrics_stacks_denied if {
	some m in values.deny with data.catalog as catalog with input as with_components(base_eks, {"kube-prometheus-stack": {}, "victoria-metrics-k8s-stack": {}})
	contains(m, "kube-prometheus-stack and victoria-metrics-k8s-stack")
}

test_monitor_on_monitorable_component_passes if {
	count(values.deny) == 0 with data.catalog as catalog with input as with_components(base_bm, {"keda": {"monitor": true}, "rook": {"monitor": false}})
}

test_monitor_without_monitor_values_denied if {
	some m in values.deny with data.catalog as catalog with input as with_components(base_eks, {"kargo": {"monitor": true}})
	startswith(m, "components.kargo has no monitor values")
}

test_monitor_must_be_a_boolean if {
	every v in ["false", null, 1] {
		values.deny["components.keda.monitor must be true or false"] with data.catalog as catalog with input as with_components(base_eks, {"keda": {"monitor": v}})
	}
}

values_repo := {"url": "https://github.com/example/infra-live.git", "revision": "main", "path": "kubernetes/a/values.yaml"}

test_values_repo_passes if {
	count(values.deny) == 0 with data.catalog as catalog with input as object.union(base_bm, {"valuesRepo": values_repo, "secretRefs": object.union(base_bm.secretRefs, {"valuesRepoToken": "op://${OP_VAULT}/infra-live-argocd/token"})})
}

test_values_repo_needs_url_and_path if {
	values.deny["valuesRepo needs url (an https Git URL) and path (string)"] with data.catalog as catalog with input as object.union(base_bm, {"valuesRepo": {"revision": "main"}})
}

test_values_repo_path_may_be_platform_yaml if {
	count(values.deny) == 0 with data.catalog as catalog with input as object.union(base_bm, {"valuesRepo": object.union(values_repo, {"path": "kubernetes/a/platform.yaml"}), "secretRefs": object.union(base_bm.secretRefs, {"valuesRepoToken": "op://${OP_VAULT}/infra-live-argocd/token"})})
}

test_values_repo_path_must_name_the_cluster if {
	every p in ["kubernetes/other/values.yaml", "kubernetes/other/platform.yaml", "kubernetes/clusters/a.yaml", "a/values.yaml", "kubernetes/a/cluster.yaml"] {
		values.deny["valuesRepo.path must end in /a/values.yaml or /a/platform.yaml, in the folder named for clusterName"] with data.catalog as catalog
			with input as object.union(base_bm, {"valuesRepo": object.union(values_repo, {"path": p})})
	}
}

test_values_repo_token_without_repo_denied if {
	values.deny["secretRefs.valuesRepoToken is only allowed with valuesRepo"] with data.catalog as catalog with input as object.union(base_bm, {"secretRefs": object.union(base_bm.secretRefs, {"valuesRepoToken": "op://v/i/f"})})
}

test_git_revision_passes if {
	count(values.deny) == 0 with data.catalog as catalog with input as object.union(base_bm, {"gitRevision": "v0.3.0"})
}

test_git_revision_must_be_a_string if {
	values.deny["wrong type for gitRevision: expected string"] with data.catalog as catalog with input as object.union(base_bm, {"gitRevision": 3})
}

test_labels_accepted if {
	count(values.deny) == 0 with data.catalog as catalog with data.reservedLabels as ["app"]
		with input as object.union(base_bm, {"labels": {"env": "homelab", "example.com/team": "a.b_c-1"}, "components": {"cert-manager": {"labels": {"owner": "me"}}}})
}

test_bad_labels_denied if {
	every labels, m in {
		{"app": "x"}: "labels.app is reserved",
		{"app.kubernetes.io/name": "x"}: "labels.app.kubernetes.io/name is reserved",
		{"argocd.argoproj.io/instance": "x"}: "labels.argocd.argoproj.io/instance is reserved",
		{"cost": 12}: "labels.cost must be a string",
		{"path": "a/b"}: "labels.path must be a string",
		{"empty": ""}: "labels.empty must be a string",
		{"-bad": "x"}: "labels.-bad is not a valid label key",
		{"a..b/x": "x"}: "labels.a..b/x is not a valid label key",
		{"a.-b/x": "x"}: "labels.a.-b/x is not a valid label key",
	} {
		some top in values.deny with data.catalog as catalog with data.reservedLabels as ["app"]
			with input as object.union(base_bm, {"labels": labels})
		startswith(top, m)
		some own in values.deny with data.catalog as catalog with data.reservedLabels as ["app"]
			with input as object.union(base_bm, {"components": {"cert-manager": {"labels": labels}}})
		startswith(own, concat("", ["components.cert-manager.", m]))
	}
}

test_component_labels_must_be_a_mapping if {
	values.deny["components.cert-manager.labels must be a mapping of label keys to strings"] with data.catalog as catalog
		with data.reservedLabels as []
		with input as object.union(base_bm, {"components": {"cert-manager": {"labels": "infra"}}})
}
