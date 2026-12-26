package values_test

import data.values

base_eks := {
	"clusterName": "a", "provider": "eks", "kubernetesVersion": "1.34",
	"apiServerHost": "x.eks.amazonaws.com", "apiServerPort": 443,
	"region": "us-west-2", "vpcId": "vpc-1",
	"secretRefs": {
		"onepasswordCredentials": "op://v/i/creds", "onepasswordToken": "op://v/i/token",
		"kargoAdminPasswordHash": "op://v/i/hash", "kargoTokenSigningKey": "op://v/i/key",
	},
}

base_bm := object.union(object.remove(base_eks, ["region", "vpcId"]), {
	"provider": "baremetal", "apiServerHost": "localhost", "apiServerPort": 7445,
	"lbIpPool": ["10.0.0.0/28"],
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

test_domain_on_baremetal_requires_cloudflare_ref if {
	values.deny["missing required key: secretRefs.cloudflareApiToken"] with data.catalog as catalog with input as object.union(base_bm, {"domain": "example.com", "disable": ["kubechecks"]})
}

test_domain_requires_github_ref_when_kubechecks_enabled if {
	values.deny["missing required key: secretRefs.githubToken"] with data.catalog as catalog with input as object.union(base_eks, {"domain": "example.com"})
}

test_kargo_refs_not_required_when_disabled if {
	inp := object.union(object.remove(base_eks, ["secretRefs"]), {
		"secretRefs": {"onepasswordCredentials": "op://v/i/c", "onepasswordToken": "op://v/i/t"},
		"disable": ["kargo"],
	})
	count(values.deny) == 0 with data.catalog as catalog with input as inp
}

test_disable_core_project_denied if {
	some m in values.deny with data.catalog as catalog with input as object.union(base_eks, {"disable": ["cert-manager"]})
	contains(m, "cert-manager")
}

test_disable_longhorn_allowed if count(values.deny) == 0 with data.catalog as catalog with input as object.union(base_bm, {"disable": ["longhorn"]})

test_disable_unknown_name_denied if {
	some m in values.deny with data.catalog as catalog with input as object.union(base_eks, {"disable": ["nope"]})
	contains(m, "nope")
}

test_both_storage_disabled_requires_default_sc if {
	values.deny["missing required key: defaultStorageClass"] with data.catalog as catalog with input as object.union(base_bm, {"disable": ["longhorn", "local-path-provisioner"]})
}

test_default_sc_with_longhorn_denied if {
	some m in values.deny with data.catalog as catalog with input as object.union(base_bm, {"defaultStorageClass": "nfs"})
	contains(m, "defaultStorageClass")
}

test_default_sc_on_eks_denied if {
	some m in values.deny with data.catalog as catalog with input as object.union(base_eks, {"defaultStorageClass": "gp2"})
	contains(m, "defaultStorageClass")
}

test_byo_storage_passes if {
	count(values.deny) == 0 with data.catalog as catalog with input as object.union(base_bm, {"disable": ["longhorn", "local-path-provisioner"], "defaultStorageClass": "nfs"})
}

test_wrong_type_denied if {
	some m in values.deny with data.catalog as catalog with input as object.union(base_eks, {"apiServerPort": "443"})
	contains(m, "apiServerPort")
}

catalog := [
	{"name": "kargo", "layer": "platform", "optional": true}, {"name": "kubechecks", "layer": "platform", "optional": true},
	{"name": "kubevirt", "layer": "platform", "optional": true}, {"name": "cert-manager", "layer": "core"},
	{"name": "longhorn", "layer": "core", "optional": true}, {"name": "local-path-provisioner", "layer": "core", "optional": true},
]

optin_catalog := array.concat(catalog, [{"name": "zot", "layer": "core", "optIn": true, "providers": ["baremetal"]}])

test_enable_opt_in_component_passes if {
	count(values.deny) == 0 with data.catalog as optin_catalog with input as object.union(base_bm, {"enable": ["zot"], "pullThroughCacheIp": "10.0.0.5"})
}

test_enable_non_opt_in_component_denied if {
	some m in values.deny with data.catalog as optin_catalog with input as object.union(base_bm, {"enable": ["kargo"]})
	contains(m, "kargo")
}

test_disable_opt_in_component_denied if {
	some m in values.deny with data.catalog as optin_catalog with input as object.union(base_bm, {"disable": ["zot"]})
	contains(m, "zot")
}

test_zot_requires_cache_ip if {
	values.deny["missing required key: pullThroughCacheIp"] with data.catalog as optin_catalog with input as object.union(base_bm, {"enable": ["zot"]})
}

test_cache_ip_without_zot_denied if {
	some m in values.deny with data.catalog as optin_catalog with input as object.union(base_bm, {"pullThroughCacheIp": "10.0.0.5"})
	contains(m, "pullThroughCacheIp")
}

test_zot_on_eks_denied if {
	some m in values.deny with data.catalog as optin_catalog with input as object.union(base_eks, {"enable": ["zot"], "pullThroughCacheIp": "10.0.0.5"})
	contains(m, "ECR")
}

base_doks := object.union(object.remove(base_eks, ["region", "vpcId", "apiServerHost", "apiServerPort"]), {"provider": "doks"})

agent_catalog := array.concat(catalog, [
	{"name": "argocd-agent", "layer": "core", "optIn": true, "providers": ["eks", "baremetal", "doks"]},
	{"name": "argocd-agent-principal", "layer": "core", "optIn": true, "providers": ["eks", "baremetal", "doks"]},
])

agent_refs := {
	"argocdAgentCa": "op://v/agent/ca", "argocdAgentCert": "op://v/agent/cert",
	"argocdAgentKey": "op://v/agent/key",
}

test_valid_doks_passes if count(values.deny) == 0 with data.catalog as catalog with input as base_doks

test_eks_still_requires_api_server if {
	values.deny["missing required key: apiServerHost"] with data.catalog as catalog with input as object.remove(base_eks, ["apiServerHost"])
}

test_doks_domain_requires_digitalocean_token if {
	values.deny["missing required key: secretRefs.digitaloceanToken"] with data.catalog as catalog with input as object.union(base_doks, {"domain": "do.example.com", "disable": ["kubechecks"]})
}

test_agent_requires_principal_and_refs if {
	inp := object.union(base_eks, {"enable": ["argocd-agent"]})
	values.deny["missing required key: argocdAgent"] with data.catalog as agent_catalog with input as inp
	values.deny["missing required key: secretRefs.argocdAgentCert"] with data.catalog as agent_catalog with input as inp
}

test_agent_with_principal_and_refs_passes if {
	inp := object.union(base_eks, {
		"enable": ["argocd-agent"],
		"argocdAgent": {"principalAddress": "agent.hub.example.com", "principalPort": 443},
		"secretRefs": object.union(base_eks.secretRefs, agent_refs),
	})
	count(values.deny) == 0 with data.catalog as agent_catalog with input as inp
}

test_principal_requires_jwt_key if {
	inp := object.union(base_eks, {"enable": ["argocd-agent-principal"], "secretRefs": object.union(base_eks.secretRefs, agent_refs)})
	values.deny["missing required key: secretRefs.argocdAgentJwtKey"] with data.catalog as agent_catalog with input as inp
}

test_agent_settings_without_agent_denied if {
	inp := object.union(base_eks, {"argocdAgent": {"principalAddress": "x", "principalPort": 443}})
	some m in values.deny with data.catalog as agent_catalog with input as inp
	contains(m, "argocdAgent")
}

rook_catalog := array.concat(catalog, [{"name": "rook", "layer": "core", "optIn": true, "providers": ["baremetal"]}])

rook_bm := object.union(base_bm, {"enable": ["rook"], "disable": ["longhorn"]})

test_rook_with_longhorn_disabled_passes if count(values.deny) == 0 with data.catalog as rook_catalog with input as rook_bm

test_rook_requires_longhorn_disabled if {
	some m in values.deny with data.catalog as rook_catalog with input as object.union(base_bm, {"enable": ["rook"]})
	contains(m, "longhorn")
}

test_rook_needs_no_default_sc if {
	count(values.deny) == 0 with data.catalog as rook_catalog with input as object.union(rook_bm, {"disable": ["longhorn", "local-path-provisioner"]})
}

test_default_sc_with_rook_denied if {
	some m in values.deny with data.catalog as rook_catalog with input as object.union(rook_bm, {"disable": ["longhorn", "local-path-provisioner"], "defaultStorageClass": "nfs"})
	contains(m, "defaultStorageClass")
}

test_rook_on_eks_has_no_effect if count(values.deny) == 0 with data.catalog as rook_catalog with input as object.union(base_eks, {"enable": ["rook"]})

id_catalog := array.concat(catalog, [
	{"name": "authentik", "layer": "platform", "optIn": true}, {"name": "keycloak", "layer": "platform", "optIn": true},
	{"name": "oauth2-proxy", "layer": "platform", "optIn": true},
])

id_refs := object.union(base_eks.secretRefs, {
	"authentikSecretKey": "op://v/a/k", "authentikPostgresPassword": "op://v/a/p",
	"keycloakAdminPassword": "op://v/k/a", "keycloakPostgresPassword": "op://v/k/p",
	"oauth2ProxyClientId": "op://v/o/i", "oauth2ProxyClientSecret": "op://v/o/s", "oauth2ProxyCookieSecret": "op://v/o/c",
})

id_eks := object.union(base_eks, {
	"enable": ["authentik", "keycloak", "oauth2-proxy"], "secretRefs": id_refs,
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

test_identity_needs_its_secrets if {
	d := values.deny with data.catalog as id_catalog with input as object.union(object.remove(id_eks, ["secretRefs"]), {"secretRefs": base_eks.secretRefs})
	d["missing required key: secretRefs.authentikPostgresPassword"]
	d["missing required key: secretRefs.keycloakAdminPassword"]
	d["missing required key: secretRefs.oauth2ProxyCookieSecret"]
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
	"enable": ["csi-driver-nfs", "democratic-csi"],
	"nfs": {"server": "nas", "share": "/export"}, "democraticCsi": {"driver": "freenas-api-iscsi"},
	"secretRefs": {"democraticCsiConfig": "op://v/d/config"},
})

test_csi_drivers_pass if count(values.deny) == 0 with data.catalog as csi_catalog with input as csi_bm

test_csi_drivers_need_settings_and_config if {
	d := values.deny with data.catalog as csi_catalog with input as object.remove(
		object.union(csi_bm, {"secretRefs": base_bm.secretRefs}),
		["nfs", "democraticCsi"],
	)
	d["missing required key: nfs"]
	d["missing required key: democraticCsi"]
}

test_democratic_csi_needs_config_ref if {
	values.deny["missing required key: secretRefs.democraticCsiConfig"] with data.catalog as csi_catalog
		with input as object.union(object.remove(csi_bm, ["secretRefs"]), {"secretRefs": base_bm.secretRefs})
}

test_csi_settings_without_enable_denied if {
	some m in values.deny with data.catalog as csi_catalog with input as object.union(csi_bm, {"enable": []})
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
	"secretRefs": object.union(base_eks.secretRefs, {"grafanaAdminPassword": "op://v/g/p"}),
})

test_metrics_stack_with_grafana_passes if count(values.deny) == 0 with data.catalog as obs_catalog with input as obs_eks

test_both_metrics_stacks_denied if {
	d := values.deny with data.catalog as obs_catalog with input as object.union(obs_eks, {"enable": ["kube-prometheus-stack", "victoria-metrics-k8s-stack"]})
	some m in d
	contains(m, "kube-prometheus-stack and victoria-metrics-k8s-stack")
}

test_grafana_needs_its_admin_password if {
	d := values.deny with data.catalog as obs_catalog with input as object.union(object.remove(obs_eks, ["secretRefs"]), {"secretRefs": base_eks.secretRefs})
	d["missing required key: secretRefs.grafanaAdminPassword"]
}

arc_catalog := array.concat(catalog, [{"name": "arc", "layer": "platform", "optIn": true}])

arc_eks := object.union(base_eks, {
	"enable": ["arc"], "arc": {"githubConfigUrl": "https://github.com/example"},
	"secretRefs": object.union(base_eks.secretRefs, {
		"arcGithubAppId": "op://v/a/id", "arcGithubAppInstallationId": "op://v/a/inst", "arcGithubAppPrivateKey": "op://v/a/key",
	}),
})

test_arc_passes if count(values.deny) == 0 with data.catalog as arc_catalog with input as arc_eks

test_arc_needs_its_settings_and_app if {
	d := values.deny with data.catalog as arc_catalog with input as object.union(object.remove(arc_eks, ["arc", "secretRefs"]), {"secretRefs": base_eks.secretRefs})
	d["missing required key: arc"]
	d["missing required key: secretRefs.arcGithubAppPrivateKey"]
}

test_arc_settings_without_enable_denied if {
	d := values.deny with data.catalog as arc_catalog with input as object.union(arc_eks, {"enable": []})
	d["arc is only allowed when arc is enabled"]
}

test_arc_settings_shape_checked if {
	d := values.deny with data.catalog as arc_catalog with input as object.union(arc_eks, {"arc": {"githubConfigUrl": "https://github.com/example", "maxRunners": "5"}})
	d["arc needs githubConfigUrl (string) and optionally maxRunners (number)"]
}

mon_catalog := array.concat(catalog, [{"name": "keda", "layer": "platform", "optional": true, "monitor": "x: 1"}])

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

test_openbao_needs_its_seal_key if {
	d := values.deny with data.catalog as bao_catalog with input as object.union(base_eks, {"enable": ["openbao"]})
	d["missing required key: secretRefs.openbaoSealKey"]
}

test_openbao_with_seal_key_passes if {
	count(values.deny) == 0 with data.catalog as bao_catalog with input as object.union(base_eks, {
		"enable": ["openbao"],
		"secretRefs": object.union(base_eks.secretRefs, {"openbaoSealKey": "op://v/b/seal-key"}),
	})
}

ts_catalog := array.concat(catalog, [{"name": "tailscale-operator", "layer": "platform", "optIn": true}])

test_tailscale_needs_its_oauth_client if {
	d := values.deny with data.catalog as ts_catalog with input as object.union(base_eks, {"enable": ["tailscale-operator"]})
	d["missing required key: secretRefs.tailscaleOauthClientId"]
	d["missing required key: secretRefs.tailscaleOauthClientSecret"]
}

test_tailscale_with_oauth_client_passes if {
	count(values.deny) == 0 with data.catalog as ts_catalog with input as object.union(base_eks, {
		"enable": ["tailscale-operator"],
		"secretRefs": object.union(base_eks.secretRefs, {
			"tailscaleOauthClientId": "op://v/ts/client-id",
			"tailscaleOauthClientSecret": "op://v/ts/client-secret",
		}),
	})
}

velero_catalog := array.concat(catalog, [{"name": "velero", "layer": "platform", "optIn": true}])

velero_eks := object.union(base_eks, {
	"enable": ["velero"], "velero": {"bucket": "b", "region": "us-west-2"},
	"secretRefs": object.union(base_eks.secretRefs, {"veleroRepoPassword": "op://v/velero/repo-password"}),
})

test_velero_on_eks_passes_without_credentials if count(values.deny) == 0 with data.catalog as velero_catalog with input as velero_eks

test_velero_needs_its_settings_and_repo_password if {
	d := values.deny with data.catalog as velero_catalog with input as object.union(object.remove(velero_eks, ["velero", "secretRefs"]), {"secretRefs": base_eks.secretRefs})
	d["missing required key: velero"]
	d["missing required key: secretRefs.veleroRepoPassword"]
}

test_velero_needs_credentials_for_another_store if {
	d := values.deny with data.catalog as velero_catalog with input as object.union(velero_eks, {"velero": {"s3Url": "https://s3.example.com"}})
	d["missing required key: secretRefs.veleroCredentials"]
}

test_velero_needs_credentials_off_eks if {
	d := values.deny with data.catalog as velero_catalog with input as object.union(velero_eks, {"provider": "doks"})
	d["missing required key: secretRefs.veleroCredentials"]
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

values_repo := {"url": "https://github.com/example/infra-live.git", "revision": "main", "path": "kubernetes/clusters/a.yaml"}

test_values_repo_passes if {
	count(values.deny) == 0 with data.catalog as catalog with input as object.union(base_bm, {"valuesRepo": values_repo, "secretRefs": object.union(base_bm.secretRefs, {"valuesRepoToken": "op://${OP_VAULT}/infra-live-argocd/token"})})
}

test_values_repo_needs_url_and_path if {
	values.deny["valuesRepo needs url (an https Git URL) and path (string)"] with data.catalog as catalog with input as object.union(base_bm, {"valuesRepo": {"revision": "main"}})
}

test_values_repo_path_must_name_the_cluster if {
	values.deny["valuesRepo.path must end in /a.yaml, the file named for clusterName"] with data.catalog as catalog with input as object.union(base_bm, {"valuesRepo": object.union(values_repo, {"path": "kubernetes/clusters/other.yaml"})})
}

test_values_repo_token_without_repo_denied if {
	values.deny["secretRefs.valuesRepoToken is only allowed with valuesRepo"] with data.catalog as catalog with input as object.union(base_bm, {"secretRefs": object.union(base_bm.secretRefs, {"valuesRepoToken": "op://v/i/f"})})
}
