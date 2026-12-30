# Change a cluster's components

Add, remove, or configure components in the `components` map of the cluster's file. It works the same way for every
component. Commit and push, and Argo CD applies the change.

## Prerequisites

- A cluster that is [already up](bring-up-a-cluster.md), and push access to the repo that holds its file.
- The component's row in the [catalog](catalog.md). It says whether the component is opt-in, and on which providers.

## Add a component

1. List it under `components`. Use `{}` when there is nothing to set:

   ```yaml
   components:
     grafana: {}
     zot:
       ip: 10.10.0.5
   ```

   Some components need settings, such as zot's `ip`. The complete example for your provider in
   [`examples/`](../examples/) shows them all, and the [design doc](design.md#optional-components) explains them.

2. If the component reads a Secret, copy its ExternalSecret from [`examples/config/`](../examples/config/) into the
   cluster's folder.

3. Commit and push.

`zot` needs one more step. Apply the output of `scripts/talos-registry-patch <path to the cluster's file>` to the Talos
machine config, so that nodes pull through it.

## Configure a component

Any component can carry these keys, including the ones that are always installed:

```yaml
components:
  keda:
    version: <chart version> # exact; without it, the catalog's version runs
    monitor: true # needs a metrics stack
    values: # anything the chart accepts
      operator:
        replicaCount: 2
    labels: # on its objects and pods
      owner: platform
```

- Your `values` are merged over this project's and win. A list replaces the whole list, and you can undo a default the
  platform relies on.
- CI here tests only the catalog's versions and values, so test your own.
- Never put a secret in `values`. Reference a Secret from the cluster's folder instead.

## Label what the platform installs

The platform's pods, namespaces, and Applications carry these labels. So do a chart's other objects, where the chart has a
setting for them:

- `tier: infra`
- `category`: `storage`, `compute`, `security`, `networking`, `observability`, `data`, or `system`
- `provisioner: argocd`
- `repo`: the file to edit, with a dot for each slash, such as `infra-live.clusters.homelab.platform.yaml`

Note: any change to these restarts the pods that carry them. At the top level, that's nearly every platform pod, Cilium's
included.

Add your own for the whole cluster, or for one component. A component's labels win over the cluster's, and both win over
the defaults.

```yaml
labels:
  env: homelab

components:
  grafana:
    labels:
      owner: observability
```

Values have to be strings, so quote numbers. Keys that charts already use, such as `app`, `component`, and
`role`, are rejected.

OpenBao's pods don't restart on their own, so they keep their old labels until you delete them, one at a time. Unseal each
one, if yours don't unseal themselves, before you delete the next.

To list what's running for security:

```bash
kubectl get pods --all-namespaces --selector tier=infra,category=security
```

The pods of `longhorn`, `kubevirt`, `cdi`, `openeverest`, and `argocd-agent` don't carry the labels, because their charts
have no setting for it. Their Applications and namespaces do. The same goes for one helper each in `rook` (the CSI
operator) and `openeverest` (the preflight Job). See
[ADR 100](adr/0100-label-everything-the-platform-installs.md).

## Remove a component

Note: move your data off a storage component or a database first. Argo CD deletes what it installed as soon as you
push.

1. Delete the resources that you created for the component, while its controller still runs to clean up after them.
2. Remove the component's entry, then commit and push.

Argo CD keeps the component's CRDs, and any of its resources you left, but nothing acts on them any more. A component
that another one brings in, such as `kube-state-metrics`, stays until you remove that one too.

Don't replace Cilium with another CNI on a running cluster, because its network goes down.

## Verify

Check the file from a checkout of this repo, at the release the cluster runs:

```bash
mise exec -- scripts/check-values <path to the cluster's file>
```

It names each mistake and what to write instead. Argo CD makes most of the same checks, and changes nothing when one
fails. After you push, look at what it did:

```bash
kubectl --namespace argocd get applications
```

## Next steps

- [Upgrade the cluster](upgrade.md)
- [Design](design.md#optional-components), for what each component does and its limits
