# Validates clusters/<name>.yaml (docs/spec/values ClusterValues).
# Catalog names and replaced keys come from data (cluster/values.yaml).
package values

allowed_providers := {"eks", "baremetal", "doks"}

# Only what the bootstrap seeds; add-on Secrets come from the cluster's config folder (ConfigSecrets).
secret_keys := {"onepasswordCredentials", "onepasswordToken", "valuesRepoToken"}

allowed_keys := {
	"clusterName", "provider", "externalCni", "components", "labels", "defaultStorageClass", "secretRefs",
	"valuesRepo", "gitRevision",
}

types := {
	"clusterName": "string", "provider": "string", "externalCni": "boolean", "components": "object", "labels": "object",
	"defaultStorageClass": "string", "secretRefs": "object", "valuesRepo": "object", "gitRevision": "string",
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
settings[name] := on_provider(all_settings) if some name, all_settings in component_settings

on_provider(all_settings) := {key: setting |
	some key, setting in all_settings
	input.provider in object.get(setting, "providers", allowed_providers)
}

component_settings := {
	"argocd-agent": {"principalAddress": text, "principalPort": number},
	"arc": {"githubConfigUrl": text, "maxRunners": optional(number)},
	"authentik": postgres,
	"cilium": {"lbIpPool": object.union(cidrs, {"providers": {"baremetal"}})},
	"csi-driver-nfs": {"server": text, "share": text},
	"democratic-csi": {"driver": text},
	"keycloak": postgres,
	"oauth2-proxy": {"issuerUrl": text},
	"truenas-csi": {"url": wss_url, "pool": text},
	"velero": {"bucket": text, "region": text, "s3Url": optional(url), "schedule": optional(text)},
	"zot": {"ip": text},
}

text := {"want": "a string", "pattern": `\S`, "required": true}

number := {"want": "a number", "required": true}

cidrs := {"want": "a list of one or more CIDRs", "list": true, "required": true}

url := {"want": "an http or https URL", "pattern": `^https?://\S+$`, "required": true}

wss_url := {"want": "a wss URL", "pattern": `^wss://\S+$`, "required": true}

postgres := {"postgresHost": text, "postgresPort": optional(number)}

optional(setting) := object.union(setting, {"required": false})

valid(setting, value) if regex.match(setting.pattern, value)

valid(setting, value) if {
	not setting.pattern
	not setting.list
	is_number(value)
}

valid(setting, value) if {
	setting.list
	is_array(value)
	count(value) > 0
	every cidr in value {
		net.cidr_is_valid(cidr)
	}
}

required contains k if some k in {"clusterName", "provider"}

# This project installs Cilium: DOKS manages its own.
runs_cilium if "cilium" in (listed & offered)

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

deny contains sprintf("components.%s takes only values; set version, monitor, and labels on components.%s", [name, lead]) if {
	some name in listed
	lead := entries[name].follows
	object.keys(components[name]) != {"values"}
}

no_change := "components.%s changes nothing, because it isn't opt-in; set its version, monitor, values, or labels, or remove it"

deny contains sprintf(no_change, [name]) if {
	some name in listed
	entries[name]
	not entries[name].optIn
	not entries[name].follows
	object.keys(components[name]) & {"version", "monitor", "values", "labels"} == set()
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

# Every set of labels, by where it is (PlatformLabels). The chart checks these too (apps.checkLabels).
label_sets["labels"] := input.labels if is_object(input.labels)

label_sets[sprintf("components.%s.labels", [name])] := c.labels if {
	some name, c in components
	is_object(c.labels)
}

deny contains sprintf("components.%s.labels must be a mapping of label keys to strings", [name]) if {
	some name, c in components
	"labels" in object.keys(c)
	not is_object(c.labels)
}

deny contains sprintf("%s.%s is reserved: charts or this platform set it", [at, key]) if {
	some at, labels in label_sets
	some key, _ in labels
	reserved_label(key)
}

reserved_label(key) if key in data.reservedLabels

reserved_label(key) if regex.match(`^([^/]*[.])?(kubernetes[.]io|k8s[.]io|helm[.]sh|argoproj[.]io)/`, key)

deny contains sprintf("%s.%s is not a valid label key", [at, key]) if {
	some at, labels in label_sets
	some key, _ in labels
	not valid_label_key(key)
}

valid_label_key(key) if {
	count(split(key, "/")[0]) <= 253
	regex.match(
		`^([a-z0-9]([-a-z0-9]*[a-z0-9])?([.][a-z0-9]([-a-z0-9]*[a-z0-9])?)*/)?[A-Za-z0-9]([-A-Za-z0-9_.]{0,61}[A-Za-z0-9])?$`,
		key,
	)
}

label_value_rule := concat(" ", [
	"%s.%s must be a string of up to 63 letters, digits, dashes, underscores, and dots,",
	"starting and ending with a letter or digit",
])

deny contains sprintf(label_value_rule, [at, key]) if {
	some at, labels in label_sets
	some key, value in labels
	not valid_label_value(value)
}

valid_label_value(value) if {
	is_string(value)
	regex.match(`^[A-Za-z0-9]([-A-Za-z0-9_.]{0,61}[A-Za-z0-9])?$`, value)
}

deny contains sprintf("components.%s.version: %v is not an exact version, such as %s", [name, c.version, entries[name].version]) if {
	some name, c in components
	entries[name]
	not exact_version(entries[name], c.version)
}

exact_version(_, version) if regex.match(`^v?[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z]+([.-][0-9A-Za-z]+)*)?$`, version)

# A chart from git may also run at a full commit.
exact_version(entry, version) if {
	entry.path
	regex.match(`^[0-9a-f]{40}$`, version)
}

# The chart checks this too (apps.checkValues), and lbIpPool's presence.
deny contains sprintf("components.%s.values needs %s on %s", [name, key, input.provider]) if {
	some name in offered
	on_cluster(name)
	some key in must_be_set(name)
	blank(object.get(components, [name, "values", key], null))
}

must_be_set(name) := required_values | never_blank if {
	required_values := {k | some k in entries[name].requiredValues[input.provider]}
	never_blank := {k |
		some k in entries[name].neverBlank
		k in object.keys(components[name].values)
	}
}

blanks := {null, false, 0, [], {}}

blank(value) if value in blanks

# external-dns drops a zone of only spaces and dots, and then manages every zone.
blank(value) if regex.match(`^[\s.]*$`, value)

blank(value) if {
	is_array(value)
	some item in value
	blank_item(item)
}

blank_item(item) if item in blanks

blank_item(item) if regex.match(`^[\s.]*$`, item)

on_cluster(name) if name in listed

on_cluster(name) if not entries[name].optIn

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
	allowed := {"version", "monitor", "values", "labels"} | object.keys(object.get(settings, name, {}))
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
deny contains msg if {
	is_string(input.valuesRepo.path)
	not path_names_cluster(input.valuesRepo.path, input.clusterName)
	n := input.clusterName
	msg := sprintf("valuesRepo.path must end in /%s/values.yaml or /%s/platform.yaml, in the folder named for clusterName", [n, n])
}

path_names_cluster(path, name) if {
	some file in ["values.yaml", "platform.yaml"]
	endswith(path, sprintf("/%s/%s", [name, file]))
}

deny contains "secretRefs.valuesRepoToken is only allowed with valuesRepo" if {
	input.secretRefs.valuesRepoToken
	not input.valuesRepo
}
