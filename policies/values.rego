# Validates clusters/<name>.yaml (docs/spec/values ClusterValues).
# Catalog names and replaced keys come from data (cluster/values.yaml).
package values

allowed_providers := {"eks", "baremetal", "doks"}

# Only what the bootstrap seeds; add-on Secrets come from the cluster's config folder (ConfigSecrets).
secret_keys := {"onepasswordCredentials", "onepasswordToken", "valuesRepoToken"}

allowed_keys := {
	"clusterName", "provider", "kubernetesVersion", "apiServerHost", "apiServerPort",
	"domain", "region", "vpcId", "lbIpPool", "coreOnly", "components", "defaultStorageClass", "secretRefs", "externalCni",
	"valuesRepo", "gitRevision",
}

types := {
	"clusterName": "string", "provider": "string", "kubernetesVersion": "string",
	"apiServerHost": "string", "apiServerPort": "number", "domain": "string",
	"region": "string", "vpcId": "string", "lbIpPool": "array", "coreOnly": "boolean",
	"components": "object", "defaultStorageClass": "string", "secretRefs": "object",
	"valuesRepo": "object", "gitRevision": "string", "externalCni": "boolean",
}

entries[e.name] := e if some e in data.catalog

components := object.get(input, "components", {})

listed := object.keys(components)

# Entries this provider has; listing any other has no effect.
offered contains name if {
	some name, e in entries
	input.provider in object.get(e, "providers", allowed_providers)
}

# The settings each component takes in its components entry, beside version, monitor, and values.
settings := {
	"argocd-agent": {"principalAddress": text, "principalPort": number},
	"arc": {"githubConfigUrl": text, "maxRunners": optional(number)},
	"authentik": postgres,
	"csi-driver-nfs": {"server": text, "share": text},
	"democratic-csi": {"driver": text},
	"keycloak": postgres,
	"oauth2-proxy": {"issuerUrl": text},
	"velero": {"bucket": text, "region": text, "s3Url": optional(url), "schedule": optional(text)},
	"zot": {"ip": text},
}

text := {"want": "a string", "pattern": `\S`, "required": true}

number := {"want": "a number", "required": true}

url := {"want": "an http or https URL", "pattern": `^https?://\S+$`, "required": true}

postgres := {"postgresHost": text, "postgresPort": optional(number)}

optional(setting) := object.union(setting, {"required": false})

valid(setting, value) if regex.match(setting.pattern, value)

valid(setting, value) if {
	not setting.pattern
	is_number(value)
}

required contains k if some k in {"clusterName", "provider", "kubernetesVersion"}

# This project installs Cilium: DOKS manages its own.
runs_cilium if "cilium" in (listed & offered)

# Only Cilium uses the API server address.
required contains k if {
	runs_cilium
	some k in {"apiServerHost", "apiServerPort"}
}

required contains "region" if input.provider == "eks"

required contains "vpcId" if input.provider == "eks"

required contains "lbIpPool" if {
	input.provider == "baremetal"
	runs_cilium
}

required contains "domain" if "kubechecks" in listed

# Each provides the default StorageClass. The chart checks this too (apps.checkValues).
storage_choices contains s if some s in ({"longhorn", "rook", "local-path-provisioner"} & listed)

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
	some k in (object.keys(input) - object.keys(data.replacedKeys))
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

deny contains sprintf("%s is gone: %s", [k, instead]) if {
	some k, instead in data.replacedKeys
	k in object.keys(input)
}

deny contains "defaultStorageClass is only allowed on baremetal; core provides the default StorageClass elsewhere" if {
	input.defaultStorageClass
	input.provider != "baremetal"
}

external_cni if input.externalCni == true

cni_choices contains "cilium" if runs_cilium

cni_choices contains "externalCni" if external_cni

# The chart checks this too (apps.checkValues).
deny contains "eks and bare metal need exactly one CNI: cilium in components, or externalCni: true when the cluster brings its own" if {
	input.provider in {"eks", "baremetal"}
	count(cni_choices) != 1
}

deny contains "externalCni is not allowed on doks; DigitalOcean manages the CNI there" if {
	"externalCni" in object.keys(input)
	input.provider == "doks"
}

deny contains "lbIpPool needs cilium, which hands out its addresses; remove it when externalCni is true" if {
	external_cni
	input.lbIpPool
}

deny contains "zot needs cilium, which gives it components.zot.ip; it can't be used with externalCni" if {
	external_cni
	"zot" in listed
}

storage_rule := concat(" ", [
	"bare metal needs exactly one default storage: longhorn, rook, or local-path-provisioner in components,",
	"or defaultStorageClass; got %v",
])

deny contains sprintf(storage_rule, [sort(storage_choices)]) if {
	input.provider == "baremetal"
	count(storage_choices) != 1
}

deny contains "cdi is only installed with kubevirt; add kubevirt to components" if {
	input.provider == "baremetal"
	"cdi" in listed
	not "kubevirt" in listed
}

# The chart rejects bad names, mappings, versions, and values too, because Argo CD never runs this policy.
deny contains sprintf("components.%s is not in the catalog; docs/catalog.md lists every component", [name]) if {
	some name in listed
	not entries[name]
}

deny contains sprintf("components.%s must be a mapping; write {} when there is nothing to set", [name]) if {
	some name in listed
	not is_object(components[name])
}

deny contains sprintf("components.%s takes only values; set version and monitor on components.%s", [name, lead]) if {
	some name in listed
	lead := entries[name].follows
	object.keys(components[name]) != {"values"}
}

no_change := "components.%s changes nothing, because it isn't opt-in; set its version, monitor, or values, or remove it"

deny contains sprintf(no_change, [name]) if {
	some name in listed
	entries[name]
	not entries[name].optIn
	not entries[name].follows
	object.keys(components[name]) & {"version", "monitor", "values"} == set()
}

deny contains sprintf("components.%s takes no values, because it isn't a Helm chart", [name]) if {
	some name, c in components
	entries[name].kustomize
	"values" in object.keys(c)
}

deny contains sprintf("components.%s.values must be a mapping of the chart's values", [name]) if {
	some name, c in components
	"values" in object.keys(c)
	not is_object(c.values)
}

deny contains sprintf("components.%s.version: %v is not an exact version, such as %s", [name, c.version, entries[name].version]) if {
	some name, c in components
	entries[name]
	not exact_version(entries[name], c.version)
}

exact_version(_, version) if regex.match(`^v?[0-9]+\.[0-9]+\.[0-9]+$`, version)

# A chart from git may also run at a full commit.
exact_version(entry, version) if {
	entry.path
	regex.match(`^[0-9a-f]{40}$`, version)
}

deny contains sprintf("components.%s needs %s, %s", [name, key, setting.want]) if {
	some name in (listed & offered)
	some key, setting in settings[name]
	setting.required
	not key in object.keys(components[name])
}

deny contains sprintf("components.%s.%s must be %s", [name, key, setting.want]) if {
	some name in listed
	some key, setting in settings[name]
	value := components[name][key]
	not valid(setting, value)
}

deny contains sprintf("components.%s: unknown key %s; allowed: %v", [name, key, sort(allowed)]) if {
	some name in listed
	entries[name]
	allowed := {"version", "monitor", "values"} | object.keys(object.get(settings, name, {}))
	some key in object.keys(components[name])
	not key in allowed
}

deny contains "kube-prometheus-stack and victoria-metrics-k8s-stack scrape the same targets; enable only one" if {
	"kube-prometheus-stack" in listed
	"victoria-metrics-k8s-stack" in listed
}

# Entries with monitor values, or followed by an entry that has them (ADR 68).
monitorable contains object.get(e, "follows", e.name) if {
	some e in data.catalog
	e.monitor
}

deny contains sprintf("components.%s has no monitor values, so it can't be monitored; allowed: %v", [name, sort(monitorable)]) if {
	some name, c in components
	entries[name]
	"monitor" in object.keys(c)
	not entries[name].follows
	not name in monitorable
}

deny contains sprintf("components.%s.monitor must be true or false", [name]) if {
	some name, c in components
	not is_boolean(object.get(c, "monitor", true))
}

deny contains "zot runs on baremetal only; on eks, use an ECR pull-through cache configured outside the cluster" if {
	"zot" in listed
	input.provider == "eks"
}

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
