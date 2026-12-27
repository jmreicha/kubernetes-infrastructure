package values_test

import data.values

base_eks := {
	"clusterName": "a", "provider": "eks", "kubernetesVersion": "1.34",
	"apiServerHost": "x.eks.amazonaws.com", "apiServerPort": 443,
	"region": "us-west-2", "vpcId": "vpc-1",
	"secretRefs": {
		"onepasswordCredentials": "op://v/i/creds", "onepasswordToken": "op://v/i/token",
	},
}

base_bm := object.union(object.remove(base_eks, ["region", "vpcId"]), {
	"provider": "baremetal", "apiServerHost": "localhost", "apiServerPort": 7445,
	"lbIpPool": ["10.0.0.0/28"], "enable": ["longhorn"],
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

test_eks_requires_region if {
	values.deny["missing required key: region"] with data.catalog as catalog with input as object.remove(base_eks, ["region"])
}

test_baremetal_requires_lb_pool if {
	values.deny["missing required key: lbIpPool"] with data.catalog as catalog with input as object.remove(base_bm, ["lbIpPool"])
}

test_unknown_key_denied if {
	values.deny["unknown key: color"] with data.catalog as catalog with input as object.union(base_eks, {"color": "red"})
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

test_domain_on_baremetal_needs_no_secret_ref if {
	count(values.deny) == 0 with data.catalog as catalog with input as object.union(base_bm, {"domain": "example.com"})
}

test_domain_with_kubechecks_needs_no_secret_ref if {
	count(values.deny) == 0 with data.catalog as catalog with input as object.union(base_eks, {"domain": "example.com", "enable": ["kubechecks"]})
}

test_enable_required_project_denied if {
	some m in values.deny with data.catalog as catalog with input as object.union(base_eks, {"enable": ["cert-manager"]})
	contains(m, "cert-manager")
}

test_enable_unknown_name_denied if {
	some m in values.deny with data.catalog as catalog with input as object.union(base_eks, {"enable": ["nope"]})
	contains(m, "nope")
}

disable_gone := "disable is gone: nothing optional is installed by default; remove it and list every entry to keep in enable"

test_disable_denied_with_guidance if {
	every d in [["longhorn"], [], null] {
		values.deny[disable_gone] with data.catalog as catalog with input as object.union(base_eks, {"disable": d})
	}
}

test_each_storage_choice_passes if {
	every s in ["longhorn", "local-path-provisioner", "rook"] {
		count(values.deny) == 0 with data.catalog as catalog with input as object.union(base_bm, {"enable": [s]})
	}
}

one_storage := concat(" ", [
	"bare metal needs exactly one default storage: longhorn, rook, or local-path-provisioner in enable,",
	"or defaultStorageClass; got",
])

test_no_storage_denied_naming_the_choices if {
	every inp in [object.remove(base_bm, ["enable"]), object.union(base_bm, {"enable": ["kargo"]}), object.union(base_bm, {"enable": [], "defaultStorageClass": ""})] {
		values.deny[concat(" ", [one_storage, "[]"])] with data.catalog as catalog with input as inp
	}
}

test_two_storage_choices_denied if {
	every got, inp in {
		`["longhorn", "rook"]`: {"enable": ["longhorn", "rook"]},
		`["local-path-provisioner", "rook"]`: {"enable": ["rook", "local-path-provisioner"]},
		`["local-path-provisioner", "longhorn"]`: {"enable": ["longhorn", "local-path-provisioner"]},
		`["defaultStorageClass", "longhorn"]`: {"enable": ["longhorn"], "defaultStorageClass": "nfs"},
	} {
		msg := concat(" ", [one_storage, got])
		values.deny[msg] with data.catalog as catalog with input as object.union(base_bm, inp)
	}
}

test_default_sc_on_eks_denied if {
	some m in values.deny with data.catalog as catalog with input as object.union(base_eks, {"defaultStorageClass": "gp2"})
	contains(m, "defaultStorageClass")
}

test_byo_storage_passes if {
	count(values.deny) == 0 with data.catalog as catalog with input as object.union(base_bm, {"enable": [], "defaultStorageClass": "nfs"})
}

test_storage_on_eks_has_no_effect if {
	count(values.deny) == 0 with data.catalog as catalog with input as object.union(base_eks, {"enable": ["rook", "longhorn"]})
}

test_kubechecks_requires_domain if {
	values.deny["missing required key: domain"] with data.catalog as catalog with input as object.union(base_eks, {"enable": ["kubechecks"]})
}

test_cdi_requires_kubevirt if {
	some m in values.deny with data.catalog as catalog with input as object.union(base_bm, {"enable": ["longhorn", "cdi"]})
	contains(m, "kubevirt")
}

test_cdi_with_kubevirt_passes if {
	count(values.deny) == 0 with data.catalog as catalog with input as object.union(base_bm, {"enable": ["longhorn", "cdi", "kubevirt"]})
}

test_cdi_on_eks_has_no_effect if {
	count(values.deny) == 0 with data.catalog as catalog with input as object.union(base_eks, {"enable": ["cdi"]})
}

test_wrong_type_denied if {
	some m in values.deny with data.catalog as catalog with input as object.union(base_eks, {"apiServerPort": "443"})
	contains(m, "apiServerPort")
}

catalog := [
	{"name": "kargo", "layer": "platform", "optIn": true}, {"name": "kubechecks", "layer": "platform", "optIn": true},
	{"name": "kubevirt", "layer": "platform", "optIn": true}, {"name": "cert-manager", "layer": "core"},
	{"name": "longhorn", "layer": "core", "optIn": true}, {"name": "local-path-provisioner", "layer": "core", "optIn": true},
	{"name": "rook", "layer": "core", "optIn": true}, {"name": "cdi", "layer": "platform", "optIn": true},
]

optin_catalog := array.concat(catalog, [{"name": "zot", "layer": "core", "optIn": true, "providers": ["baremetal"]}])

test_enable_opt_in_component_passes if {
	count(values.deny) == 0 with data.catalog as optin_catalog with input as object.union(base_bm, {"enable": ["longhorn", "zot"], "pullThroughCacheIp": "10.0.0.5"})
}

test_zot_requires_cache_ip if {
	values.deny["missing required key: pullThroughCacheIp"] with data.catalog as optin_catalog with input as object.union(base_bm, {"enable": ["longhorn", "zot"]})
}

test_cache_ip_without_zot_denied if {
	some m in values.deny with data.catalog as optin_catalog with input as object.union(base_bm, {"pullThroughCacheIp": "10.0.0.5"})
	contains(m, "pullThroughCacheIp")
}

test_zot_on_eks_denied if {
	some m in values.deny with data.catalog as optin_catalog with input as object.union(base_eks, {"enable": ["longhorn", "zot"], "pullThroughCacheIp": "10.0.0.5"})
	contains(m, "ECR")
}

base_doks := object.union(object.remove(base_eks, ["region", "vpcId", "apiServerHost", "apiServerPort"]), {"provider": "doks"})

agent_catalog := array.concat(catalog, [
	{"name": "argocd-agent", "layer": "core", "optIn": true, "providers": ["eks", "baremetal", "doks"]},
	{"name": "argocd-agent-principal", "layer": "core", "optIn": true, "providers": ["eks", "baremetal", "doks"]},
])

test_valid_doks_passes if count(values.deny) == 0 with data.catalog as catalog with input as base_doks

test_eks_still_requires_api_server if {
	values.deny["missing required key: apiServerHost"] with data.catalog as catalog with input as object.remove(base_eks, ["apiServerHost"])
}

test_agent_requires_principal if {
	inp := object.union(base_eks, {"enable": ["argocd-agent"]})
	values.deny["missing required key: argocdAgent"] with data.catalog as agent_catalog with input as inp
}

test_agent_with_principal_passes if {
	inp := object.union(base_eks, {
		"enable": ["argocd-agent"],
		"argocdAgent": {"principalAddress": "agent.hub.example.com", "principalPort": 443},
	})
	count(values.deny) == 0 with data.catalog as agent_catalog with input as inp
}

test_principal_passes if {
	count(values.deny) == 0 with data.catalog as agent_catalog with input as object.union(base_eks, {"enable": ["argocd-agent-principal"]})
}

test_agent_settings_without_agent_denied if {
	inp := object.union(base_eks, {"argocdAgent": {"principalAddress": "x", "principalPort": 443}})
	some m in values.deny with data.catalog as agent_catalog with input as inp
	contains(m, "argocdAgent")
}

id_catalog := array.concat(catalog, [
	{"name": "authentik", "layer": "platform", "optIn": true}, {"name": "keycloak", "layer": "platform", "optIn": true},
	{"name": "oauth2-proxy", "layer": "platform", "optIn": true},
])

id_eks := object.union(base_eks, {
	"enable": ["authentik", "keycloak", "oauth2-proxy"],
	"authentik": {"postgresHost": "db"}, "keycloak": {"postgresHost": "db", "postgresPort": 25060},
	"oauth2Proxy": {"issuerUrl": "https://auth.example.com/"},
})

test_identity_add_ons_pass if count(values.deny) == 0 with data.catalog as id_catalog with input as id_eks

test_identity_needs_its_settings if {
	d := values.deny with data.catalog as id_catalog with input as object.remove(id_eks, ["authentik", "keycloak", "oauth2Proxy"])
	d["missing required key: authentik"]
	d["missing required key: keycloak"]
	d["missing required key: oauth2Proxy"]
}

test_identity_settings_without_enable_denied if {
	d := values.deny with data.catalog as id_catalog with input as object.union(id_eks, {"enable": []})
	some m in d
	contains(m, "authentik is only allowed")
}

test_identity_settings_shape_checked if {
	d := values.deny with data.catalog as id_catalog with input as object.union(object.remove(id_eks, ["keycloak", "oauth2Proxy"]), {"keycloak": {"postgresPort": "5432"}, "oauth2Proxy": {}})
	some k in d
	contains(k, "keycloak needs")
	some o in d
	contains(o, "oauth2Proxy needs")
}

csi_catalog := array.concat(catalog, [
	{"name": "csi-driver-nfs", "layer": "core", "optIn": true, "providers": ["baremetal"]},
	{"name": "democratic-csi", "layer": "core", "optIn": true, "providers": ["baremetal"]},
])

csi_bm := object.union(base_bm, {
	"enable": ["longhorn", "csi-driver-nfs", "democratic-csi"],
	"nfs": {"server": "nas", "share": "/export"}, "democraticCsi": {"driver": "freenas-api-iscsi"},
})

test_csi_drivers_pass if count(values.deny) == 0 with data.catalog as csi_catalog with input as csi_bm

test_csi_drivers_need_settings_and_config if {
	d := values.deny with data.catalog as csi_catalog with input as object.remove(csi_bm, ["nfs", "democraticCsi"])
	d["missing required key: nfs"]
	d["missing required key: democraticCsi"]
}

test_csi_settings_without_enable_denied if {
	some m in values.deny with data.catalog as csi_catalog with input as object.union(csi_bm, {"enable": ["longhorn"]})
	contains(m, "nfs is only allowed")
}

test_nfs_settings_shape_checked if {
	some m in values.deny with data.catalog as csi_catalog with input as object.union(object.remove(csi_bm, ["nfs"]), {"nfs": {"server": "nas"}})
	contains(m, "nfs needs")
}

test_csi_drivers_on_eks_have_no_effect if {
	count(values.deny) == 0 with data.catalog as csi_catalog with input as object.union(base_eks, {"enable": ["csi-driver-nfs", "democratic-csi"]})
}

obs_catalog := array.concat(catalog, [
	{"name": "kube-prometheus-stack", "layer": "core", "optIn": true},
	{"name": "victoria-metrics-k8s-stack", "layer": "core", "optIn": true},
	{"name": "grafana", "layer": "core", "optIn": true},
])

obs_eks := object.union(base_eks, {
	"enable": ["kube-prometheus-stack", "grafana"],
})

test_metrics_stack_with_grafana_passes if count(values.deny) == 0 with data.catalog as obs_catalog with input as obs_eks

test_both_metrics_stacks_denied if {
	d := values.deny with data.catalog as obs_catalog with input as object.union(obs_eks, {"enable": ["kube-prometheus-stack", "victoria-metrics-k8s-stack"]})
	some m in d
	contains(m, "kube-prometheus-stack and victoria-metrics-k8s-stack")
}

arc_catalog := array.concat(catalog, [{"name": "arc", "layer": "platform", "optIn": true}])

arc_eks := object.union(base_eks, {
	"enable": ["arc"], "arc": {"githubConfigUrl": "https://github.com/example"},
})

test_arc_passes if count(values.deny) == 0 with data.catalog as arc_catalog with input as arc_eks

test_arc_needs_its_settings if {
	d := values.deny with data.catalog as arc_catalog with input as object.remove(arc_eks, ["arc"])
	d["missing required key: arc"]
}

test_arc_settings_without_enable_denied if {
	d := values.deny with data.catalog as arc_catalog with input as object.union(arc_eks, {"enable": []})
	d["arc is only allowed when arc is enabled"]
}

test_arc_settings_shape_checked if {
	d := values.deny with data.catalog as arc_catalog with input as object.union(arc_eks, {"arc": {"githubConfigUrl": "https://github.com/example", "maxRunners": "5"}})
	d["arc needs githubConfigUrl (string) and optionally maxRunners (number)"]
}

mon_catalog := array.concat(catalog, [{"name": "keda", "layer": "platform", "optIn": true, "monitor": "x: 1"}])

test_monitor_add_of_monitorable_entry_passes if {
	count(values.deny) == 0 with data.catalog as mon_catalog with input as object.union(base_eks, {"monitor": {"add": ["keda"]}})
}

test_monitor_names_without_monitor_values_denied if {
	d := values.deny with data.catalog as mon_catalog with input as object.union(base_eks, {"monitor": {"add": ["kargo"], "remove": ["nope"]}})
	some a in d
	startswith(a, "monitor.add: kargo has no monitor values")
	some r in d
	startswith(r, "monitor.remove: nope has no monitor values")
}

test_monitor_shape_checked if {
	d := values.deny with data.catalog as mon_catalog with input as object.union(base_eks, {"monitor": {"add": "keda"}})
	d["monitor needs add and remove as lists of entry names"]
}

bao_catalog := array.concat(catalog, [{"name": "openbao", "layer": "platform", "optIn": true}])

test_openbao_passes if {
	count(values.deny) == 0 with data.catalog as bao_catalog with input as object.union(base_eks, {"enable": ["openbao"]})
}

ts_catalog := array.concat(catalog, [{"name": "tailscale-operator", "layer": "platform", "optIn": true}])

test_tailscale_passes if {
	count(values.deny) == 0 with data.catalog as ts_catalog with input as object.union(base_eks, {"enable": ["tailscale-operator"]})
}

velero_catalog := array.concat(catalog, [{"name": "velero", "layer": "platform", "optIn": true}])

velero_eks := object.union(base_eks, {
	"enable": ["velero"], "velero": {"bucket": "b", "region": "us-west-2"},
})

test_velero_on_eks_passes_without_credentials if count(values.deny) == 0 with data.catalog as velero_catalog with input as velero_eks

test_velero_needs_its_settings if {
	d := values.deny with data.catalog as velero_catalog with input as object.remove(velero_eks, ["velero"])
	d["missing required key: velero"]
}

test_velero_settings_without_enable_denied if {
	d := values.deny with data.catalog as velero_catalog with input as object.union(velero_eks, {"enable": []})
	d["velero is only allowed when velero is enabled"]
}

test_velero_settings_shape_checked if {
	every bad in [{"bucket": ""}, {"region": 1}, {"s3Url": "s3.example.com"}, {"schedule": 3}, {"buckett": "b"}] {
		d := values.deny with data.catalog as velero_catalog with input as object.union(velero_eks, {"velero": bad})
		d["velero needs bucket and region (strings), and optionally s3Url (http or https URL) and schedule (cron string)"]
	}
}

values_repo := {"url": "https://github.com/example/infra-live.git", "revision": "main", "path": "kubernetes/a/values.yaml"}

test_values_repo_passes if {
	count(values.deny) == 0 with data.catalog as catalog with input as object.union(base_bm, {"valuesRepo": values_repo, "secretRefs": object.union(base_bm.secretRefs, {"valuesRepoToken": "op://${OP_VAULT}/infra-live-argocd/token"})})
}

test_values_repo_needs_url_and_path if {
	values.deny["valuesRepo needs url (an https Git URL) and path (string)"] with data.catalog as catalog with input as object.union(base_bm, {"valuesRepo": {"revision": "main"}})
}

test_values_repo_path_must_name_the_cluster if {
	every p in ["kubernetes/other/values.yaml", "kubernetes/clusters/a.yaml", "a/values.yaml"] {
		values.deny["valuesRepo.path must end in /a/values.yaml, in the folder named for clusterName"] with data.catalog as catalog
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
