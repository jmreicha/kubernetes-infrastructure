package risk_test

import data.risk

crd(versions) := {"renderedBy": "a", "kind": "CustomResourceDefinition", "metadata": {"name": "widgets.example.com"}, "spec": {"versions": [{"name": v, "served": true} | some v in versions]}}

pvc := {"renderedBy": "a", "kind": "PersistentVolumeClaim", "metadata": {"name": "data", "namespace": "a"}, "spec": {"resources": {"requests": {"storage": "1Gi"}}}}

sts(size) := {"renderedBy": "a", "kind": "StatefulSet", "metadata": {"name": "db", "namespace": "a"}, "spec": {"volumeClaimTemplates": [{"metadata": {"name": "d"}, "spec": {"resources": {"requests": {"storage": size}}}}]}}

sc(param) := {"renderedBy": "a", "kind": "StorageClass", "metadata": {"name": "fast"}, "parameters": {"type": param}}

app(ns) := {"renderedBy": "root", "kind": "Application", "metadata": {"name": "a"}, "spec": {"destination": {"namespace": ns}}}

cm(v) := {"renderedBy": "a", "kind": "ConfigMap", "metadata": {"name": "c", "namespace": "a"}, "data": {"k": v}}

test_no_change_passes if {
	count(risk.deny) == 0 with input as {"base": [pvc, crd(["v1"])], "head": [pvc, crd(["v1"])]}
}

test_crd_deleted_fails if {
	some m in risk.deny with input as {"base": [crd(["v1"]), cm("a")], "head": [cm("a")]}
	contains(m, "CustomResourceDefinition")
}

kept_crd := object.union(crd(["v1"]), {"metadata": {"name": "widgets.example.com", "annotations": {"helm.sh/resource-policy": "keep"}}})

test_crd_of_a_removed_application_passes if {
	count(risk.deny) == 0 with input as {"base": [crd(["v1"])], "head": []}
	some m in risk.warn with input as {"base": [crd(["v1"])], "head": []}
	contains(m, "stays in the cluster")
}

test_kept_pvc_of_a_removed_application_passes if {
	kept_pvc := object.union(pvc, {"metadata": {"name": "data", "namespace": "a", "annotations": {"helm.sh/resource-policy": "keep"}}})
	count(risk.deny) == 0 with input as {"base": [kept_pvc], "head": []}
}

# Argo CD prunes it: the annotation only covers deleting the whole Application.
test_kept_crd_dropped_by_a_remaining_application_fails if {
	some m in risk.deny with input as {"base": [kept_crd, cm("a")], "head": [cm("a")]}
	contains(m, "CustomResourceDefinition")
}

# A chart can be configured to render nothing; its Application is still there to prune.
test_crd_of_an_application_left_empty_fails if {
	some m in risk.deny with input as {"base": [app("x"), crd(["v1"])], "head": [app("x")]}
	contains(m, "deletes a/CustomResourceDefinition")
}

test_version_dropped_when_another_application_takes_over_a_crd_fails if {
	moved := object.union(crd(["v1"]), {"renderedBy": "b"})
	some m in risk.deny with input as {"base": [crd(["v1", "v1beta1"])], "head": [moved]}
	contains(m, "v1beta1")
}

test_crd_taken_over_with_the_same_versions_passes if {
	moved := object.union(crd(["v1"]), {"renderedBy": "b"})
	count(risk.deny) == 0 with input as {"base": [crd(["v1"])], "head": [moved]}
}

test_crd_served_version_dropped_fails if {
	some m in risk.deny with input as {"base": [crd(["v1", "v1beta1"])], "head": [crd(["v1"])]}
	contains(m, "v1beta1")
}

test_crd_version_added_passes if {
	count(risk.deny) == 0 with input as {"base": [crd(["v1"])], "head": [crd(["v1", "v2"])]}
}

test_pvc_deleted_fails if {
	some m in risk.deny with input as {"base": [pvc], "head": []}
	contains(m, "PersistentVolumeClaim")
}

test_volume_claim_templates_changed_fails if {
	some m in risk.deny with input as {"base": [sts("1Gi")], "head": [sts("2Gi")]}
	contains(m, "volumeClaimTemplates")
}

test_storage_class_changed_fails if {
	some m in risk.deny with input as {"base": [sc("gp2")], "head": [sc("gp3")]}
	contains(m, "StorageClass")
}

relabel(d, v) := object.union(d, {"metadata": object.union(d.metadata, {"labels": {"helm.sh/chart": v}, "annotations": {"a": v}})})

# Chart bumps relabel every object they render; that alone mustn't block them.
test_storage_class_relabelled_passes if {
	count(risk.deny) == 0 with input as {"base": [relabel(sc("gp2"), "x-0.0.37")], "head": [relabel(sc("gp2"), "x-0.0.39")]}
}

test_destination_namespace_changed_fails if {
	some m in risk.deny with input as {"base": [app("a")], "head": [app("b")]}
	contains(m, "destination namespace")
}

test_other_deletion_warns_only if {
	inp := {"base": [cm("x")], "head": []}
	count(risk.deny) == 0 with input as inp
	some m in risk.warn with input as inp
	contains(m, "ConfigMap")
}

test_appproject_change_warns if {
	p := {"renderedBy": "root", "kind": "AppProject", "metadata": {"name": "core"}, "spec": {"sourceRepos": ["*"]}}
	q := json.patch(p, [{"op": "replace", "path": "/spec/sourceRepos", "value": ["x"]}])
	some m in risk.warn with input as {"base": [p], "head": [q]}
	contains(m, "AppProject")
}

test_webhook_change_warns if {
	w := {"renderedBy": "a", "kind": "ValidatingWebhookConfiguration", "metadata": {"name": "v"}, "webhooks": [{"name": "a"}]}
	x := json.patch(w, [{"op": "replace", "path": "/webhooks/0/name", "value": "b"}])
	some m in risk.warn with input as {"base": [w], "head": [x]}
	contains(m, "ValidatingWebhookConfiguration")
}

test_plain_change_is_silent if {
	inp := {"base": [cm("x")], "head": [cm("y")]}
	count(risk.deny) == 0 with input as inp
	count(risk.warn) == 0 with input as inp
}

accepting(entries) := {"base": [crd(["v1"]), pvc, cm("a")], "head": [cm("a")], "accepted": entries}

widgets := "deletes a/CustomResourceDefinition//*.example.com"

test_accepted_finding_passes_with_its_reason_and_others_still_fail if {
	entries := [{"finding": widgets, "reason": "no cluster uses widgets"}]
	denied := risk.deny with input as accepting(entries)
	denied == {"deletes a/PersistentVolumeClaim/a/data"}
	some w in risk.warn with input as accepting(entries)
	contains(w, "no cluster uses widgets")
}

test_acceptance_without_a_reason_is_ignored if {
	every entry in [{"finding": widgets}, {"finding": widgets, "reason": " "}] {
		denied := risk.deny with input as accepting([entry])
		count(denied) == 2
	}
}

# An entry has to name the Application and the kind, or one could accept everything.
test_wildcard_for_the_application_or_kind_is_ignored if {
	every f in ["**", "*/*/*/*", "deletes */CustomResourceDefinition//*", "deletes a/*/*/*", "deletes a/{CustomResourceDefinition,PersistentVolumeClaim}/**", "deletes a/*"] {
		denied := risk.deny with input as accepting([{"finding": f, "reason": "r"}])
		count(denied) == 2
	}
}

test_two_entries_can_match_one_finding if {
	entries := [{"finding": widgets, "reason": "one"}, {"finding": "deletes a/CustomResourceDefinition//widgets.example.com", "reason": "two"}]
	denied := risk.deny with input as accepting(entries)
	denied == {"deletes a/PersistentVolumeClaim/a/data"}
}
