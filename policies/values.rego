# Validates clusters/<name>.yaml (docs/spec/values ClusterValues).
# Catalog names come from data.catalog (cluster/values.yaml).
package values

allowed_providers := {"eks", "baremetal", "doks"}

# Only what the bootstrap seeds; add-on Secrets come from the cluster's config folder (ConfigSecrets).
secret_keys := {"onepasswordCredentials", "onepasswordToken", "valuesRepoToken"}

allowed_keys := {
	"clusterName", "provider", "kubernetesVersion", "apiServerHost", "apiServerPort",
	"domain", "region", "vpcId", "lbIpPool", "coreOnly", "enable", "defaultStorageClass", "secretRefs",
	"pullThroughCacheIp", "argocdAgent", "authentik", "keycloak", "oauth2Proxy", "nfs", "democraticCsi", "arc", "monitor",
	"velero", "valuesRepo", "gitRevision",
}

types := {
	"clusterName": "string", "provider": "string", "kubernetesVersion": "string",
	"apiServerHost": "string", "apiServerPort": "number", "domain": "string",
	"region": "string", "vpcId": "string", "lbIpPool": "array", "coreOnly": "boolean",
	"enable": "array", "defaultStorageClass": "string", "secretRefs": "object",
	"pullThroughCacheIp": "string", "argocdAgent": "object",
	"authentik": "object", "keycloak": "object", "oauth2Proxy": "object", "nfs": "object", "democraticCsi": "object",
	"arc": "object", "monitor": "object", "velero": "object", "valuesRepo": "object", "gitRevision": "string",
}

# Catalog entries marked optIn are off unless enabled; every other entry is always installed.
enableable contains e.name if {
	some e in data.catalog
	e.optIn
}

enabled_opt_ins := {e | some e in object.get(input, "enable", [])}

required contains k if some k in {"clusterName", "provider", "kubernetesVersion"}

# Only Cilium uses the API server address, and DOKS manages its own Cilium.
required contains k if {
	input.provider in {"eks", "baremetal"}
	some k in {"apiServerHost", "apiServerPort"}
}

required contains "argocdAgent" if "argocd-agent" in enabled_opt_ins

# Each add-on's settings key (identity and arc), keyed by catalog name.
identity := {"authentik": "authentik", "keycloak": "keycloak", "oauth2-proxy": "oauth2Proxy", "arc": "arc"}

required contains k if {
	some name, k in identity
	name in enabled_opt_ins
}

required contains "velero" if "velero" in enabled_opt_ins

# Each baremetal CSI driver's settings key, keyed by catalog name.
csi := {"csi-driver-nfs": "nfs", "democratic-csi": "democraticCsi"}

required contains k if {
	input.provider == "baremetal"
	some name, k in csi
	name in enabled_opt_ins
}

required contains "region" if input.provider == "eks"

required contains "vpcId" if input.provider == "eks"

required contains "lbIpPool" if input.provider == "baremetal"

required contains "pullThroughCacheIp" if "zot" in enabled_opt_ins

required contains "domain" if "kubechecks" in enabled_opt_ins

# Each provides the default StorageClass. The chart checks this too (apps.checkValues).
storage_choices contains s if some s in ({"longhorn", "rook", "local-path-provisioner"} & enabled_opt_ins)

storage_choices contains "defaultStorageClass" if object.get(input, "defaultStorageClass", "") != ""

required_refs contains k if some k in {"onepasswordCredentials", "onepasswordToken"}

deny contains sprintf("missing required key: %s", [k]) if {
	some k in required
	not k in object.keys(input)
}

deny contains sprintf("missing required key: secretRefs.%s", [k]) if {
	some k in required_refs
	not k in object.keys(object.get(input, "secretRefs", {}))
}

deny contains sprintf("unknown key: %s", [k]) if {
	some k in (object.keys(input) - {"disable"})
	not k in allowed_keys
}

deny contains sprintf("unknown key: secretRefs.%s", [k]) if {
	some k in object.keys(object.get(input, "secretRefs", {}))
	not k in secret_keys
}

deny contains sprintf("wrong type for %s: expected %s", [k, t]) if {
	some k, v in input
	t := types[k]
	type_name(v) != t
}

deny contains sprintf("provider must be one of %v, got %v", [allowed_providers, input.provider]) if {
	"provider" in object.keys(input)
	not input.provider in allowed_providers
}

deny contains sprintf("secretRefs.%s must be an op:// reference", [k]) if {
	some k, v in object.get(input, "secretRefs", {})
	not startswith(v, "op://")
}

deny contains "disable is gone: nothing optional is installed by default; remove it and list every entry to keep in enable" if {
	"disable" in object.keys(input)
}

deny contains "defaultStorageClass is only allowed on baremetal; core provides the default StorageClass elsewhere" if {
	input.defaultStorageClass
	input.provider != "baremetal"
}

storage_rule := concat(" ", [
	"bare metal needs exactly one default storage: longhorn, rook, or local-path-provisioner in enable,",
	"or defaultStorageClass; got %v",
])

deny contains sprintf(storage_rule, [sort(storage_choices)]) if {
	input.provider == "baremetal"
	count(storage_choices) != 1
}

deny contains "cdi is only installed with kubevirt; add kubevirt to enable" if {
	input.provider == "baremetal"
	"cdi" in enabled_opt_ins
	not "kubevirt" in enabled_opt_ins
}

deny contains sprintf("enable: %s is not opt-in; allowed: %v", [e, sort(enableable)]) if {
	some e in enabled_opt_ins
	not e in enableable
}

deny contains "kube-prometheus-stack and victoria-metrics-k8s-stack scrape the same targets; enable only one" if {
	"kube-prometheus-stack" in enabled_opt_ins
	"victoria-metrics-k8s-stack" in enabled_opt_ins
}

# Entries whose catalog entry carries monitor values (ADR 68).
monitorable contains e.name if {
	some e in data.catalog
	e.monitor
}

deny contains sprintf("monitor.%s: %s has no monitor values; allowed: %v", [k, n, sort(monitorable)]) if {
	some k in ["add", "remove"]
	some n in object.get(object.get(input, "monitor", {}), k, [])
	not n in monitorable
}

deny contains "monitor needs add and remove as lists of entry names" if {
	m := object.get(input, "monitor", {})
	some k in ["add", "remove"]
	not is_array(object.get(m, k, []))
}

deny contains "pullThroughCacheIp is only allowed when zot is enabled" if {
	input.pullThroughCacheIp
	not "zot" in enabled_opt_ins
}

deny contains "zot runs on baremetal only; on eks, use an ECR pull-through cache configured outside the cluster" if {
	"zot" in enabled_opt_ins
	input.provider == "eks"
}

deny contains "argocdAgent is only allowed when argocd-agent is enabled" if {
	input.argocdAgent
	not "argocd-agent" in enabled_opt_ins
}

deny contains "argocdAgent needs principalAddress (string) and principalPort (number)" if {
	"argocd-agent" in enabled_opt_ins
	a := object.get(input, "argocdAgent", {})
	not valid_agent(a)
}

valid_agent(a) if {
	is_string(a.principalAddress)
	is_number(a.principalPort)
}

deny contains sprintf("%s is only allowed when %s is enabled", [k, name]) if {
	some name, k in identity
	k in object.keys(input)
	not name in enabled_opt_ins
}

deny contains sprintf("%s needs postgresHost (string) and optionally postgresPort (number)", [k]) if {
	some k in {"authentik", "keycloak"}
	k in enabled_opt_ins
	not valid_postgres(object.get(input, k, {}))
}

valid_postgres(p) if {
	is_string(p.postgresHost)
	is_number(object.get(p, "postgresPort", 5432))
}

deny contains "oauth2Proxy needs issuerUrl (string)" if {
	"oauth2-proxy" in enabled_opt_ins
	not valid_proxy(object.get(input, "oauth2Proxy", {}))
}

valid_proxy(p) if is_string(p.issuerUrl)

deny contains "arc needs githubConfigUrl (string) and optionally maxRunners (number)" if {
	"arc" in enabled_opt_ins
	not valid_arc(object.get(input, "arc", {}))
}

deny contains "velero is only allowed when velero is enabled" if {
	input.velero
	not "velero" in enabled_opt_ins
}

deny contains "velero needs bucket and region (strings), and optionally s3Url (http or https URL) and schedule (cron string)" if {
	"velero" in enabled_opt_ins
	not valid_velero(object.get(input, "velero", {}))
}

valid_velero(v) if {
	object.keys(v) - {"bucket", "region", "s3Url", "schedule"} == set()
	regex.match(`^\S+$`, v.bucket)
	regex.match(`^\S+$`, v.region)
	regex.match(`^https?://\S+$`, object.get(v, "s3Url", "https://unset"))
	regex.match(`\S`, object.get(v, "schedule", "unset"))
}

valid_arc(a) if {
	is_string(a.githubConfigUrl)
	is_number(object.get(a, "maxRunners", 5))
}

deny contains sprintf("%s is only allowed when %s is enabled", [k, name]) if {
	some name, k in csi
	k in object.keys(input)
	not name in enabled_opt_ins
}

deny contains "nfs needs server and share (strings)" if {
	"nfs" in required
	not valid_nfs(object.get(input, "nfs", {}))
}

valid_nfs(n) if {
	is_string(n.server)
	is_string(n.share)
}

deny contains "democraticCsi needs driver (string), such as freenas-api-iscsi" if {
	"democraticCsi" in required
	not valid_democratic(object.get(input, "democraticCsi", {}))
}

valid_democratic(d) if is_string(d.driver)

# Values kept in another repo: Argo CD reads them from there (docs/spec/values ClusterValues).
deny contains "valuesRepo needs url (an https Git URL) and path (string)" if {
	r := input.valuesRepo
	not valid_values_repo(r)
}

valid_values_repo(r) if {
	startswith(r.url, "https://")
	is_string(r.path)
}

# The values file's folder is the cluster's config folder, which the config Application syncs.
deny contains sprintf("valuesRepo.path must end in /%s/values.yaml, in the folder named for clusterName", [input.clusterName]) if {
	is_string(input.valuesRepo.path)
	not endswith(input.valuesRepo.path, sprintf("/%s/values.yaml", [input.clusterName]))
}

deny contains "secretRefs.valuesRepoToken is only allowed with valuesRepo" if {
	input.secretRefs.valuesRepoToken
	not input.valuesRepo
}
