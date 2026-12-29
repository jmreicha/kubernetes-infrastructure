# Classifies changes between the base and head renders (docs/spec/verification Verification.Risk).
# input: {base: [doc], head: [doc]}, each doc tagged with `renderedBy`, the Application that renders it.
package risk

key(d) := sprintf("%s/%s/%s/%s", [d.renderedBy, d.kind, object.get(d.metadata, "namespace", ""), d.metadata.name])

# Comprehensions are built once; as partial rules, every lookup would scan all the documents.
# regal ignore:prefer-set-or-object-rule
base := {key(d): d | some d in input.base}

# regal ignore:prefer-set-or-object-rule
head := {key(d): d | some d in input.head}

removed contains k if {
	some k, _ in base
	not head[k]
}

changed contains k if {
	some k, d in base
	head[k]
	head[k] != d
}

head_apps contains d.renderedBy if some d in input.head

# An Application that renders nothing still prunes.
head_apps contains d.metadata.name if {
	some d in input.head
	d.kind == "Application"
}

# Deleting a whole Application leaves its CRDs behind, and anything annotated to be kept (Argo CD's
# shouldBeDeleted). An Application that stays and stops rendering them prunes them.
kept contains k if {
	some k in removed
	not base[k].renderedBy in head_apps
	stays(base[k])
}

stays(d) if d.kind == "CustomResourceDefinition"

stays(d) if d.metadata.annotations["helm.sh/resource-policy"] == "keep"

finding contains sprintf("deletes %s", [k]) if {
	some k in (removed - kept)
	base[k].kind in {"CustomResourceDefinition", "PersistentVolumeClaim", "StorageClass"}
}

warn contains sprintf("stops managing %s, which stays in the cluster", [k]) if some k in kept

served(d) := {v.name |
	some v in d.spec.versions
	v.served
}

finding contains sprintf("%s drops served version %s", [k, v]) if {
	some k in changed
	base[k].kind == "CustomResourceDefinition"
	some v in (served(base[k]) - served(head[k]))
}

# Another Application can take over a CRD that the removed one left behind.
finding contains sprintf("%s drops served version %s", [k, v]) if {
	some k in kept
	base[k].kind == "CustomResourceDefinition"
	some d in input.head
	d.kind == "CustomResourceDefinition"
	d.metadata.name == base[k].metadata.name
	some v in (served(base[k]) - served(d))
}

finding contains sprintf("%s changes volumeClaimTemplates", [k]) if {
	some k in changed
	base[k].kind == "StatefulSet"
	object.get(base[k].spec, "volumeClaimTemplates", []) != object.get(head[k].spec, "volumeClaimTemplates", [])
}

# Everything outside metadata is immutable; labels and annotations change with every chart bump.
finding contains sprintf("%s changes a StorageClass", [k]) if {
	some k in changed
	base[k].kind == "StorageClass"
	object.remove(base[k], ["metadata"]) != object.remove(head[k], ["metadata"])
}

finding contains sprintf(
	"%s changes its destination namespace from %s to %s",
	[k, base[k].spec.destination.namespace, head[k].spec.destination.namespace],
) if {
	some k in changed
	base[k].kind == "Application"
	base[k].spec.destination.namespace != head[k].spec.destination.namespace
}

warn contains sprintf("deletes %s", [k]) if {
	some k in removed
	not base[k].kind in {"CustomResourceDefinition", "PersistentVolumeClaim", "StorageClass"}
}

warn contains sprintf("changes %s", [k]) if {
	some k in changed
	base[k].kind in {"AppProject", "MutatingWebhookConfiguration", "ValidatingWebhookConfiguration"}
}

# The Application and kind must be literal, so one entry can't accept everything.
accepted contains [m, entry.reason] if {
	some m in finding
	some entry in input.accepted
	trim_space(entry.reason) != ""
	parts := split(entry.finding, "/")
	not regex.match(`[*?\[{\\]`, concat("/", array.slice(parts, 0, 2)))
	glob.match(entry.finding, ["/"], m)
}

deny contains m if some m in (finding - {m | some [m, _] in accepted})

warn contains sprintf("accepted: %s (%s)", pair) if some pair in accepted
