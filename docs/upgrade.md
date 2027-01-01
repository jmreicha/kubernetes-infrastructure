# Upgrade a cluster

Move a cluster to a newer release. These steps are for a cluster that sets `gitRevision`. One without it follows
`main`, and upgrades by itself when a change merges.

## Prerequisites

- The [release notes](https://github.com/jmreicha/kubernetes-platform/releases) for every release you skip. A title
  with `!`, such as `feat!:`, changes what the cluster's file accepts. Look for its section on this page first, because
  the order of the steps can differ.
- The tools and access that [bootstrap needs](bring-up-a-cluster.md#prerequisites).

## Upgrade

Raise `gitRevision` in the cluster's file, then commit and push. Argo CD moves everything to that release, itself and Cilium
included, so expect both to restart when the release updates them.

Leave new components for a second push, after the cluster [runs the new release](#verify). Until then, the old release can
read your file, and install its own version of the component or reject it.

## Verify

```bash
kubectl --namespace argocd get applications
```

Every Application should say `Synced` and `Healthy`. An Application that reports an error about the file hasn't changed
anything. Fix what the message names, and push again.

## If the upgrade doesn't move

A sync waits for its components to be healthy, and ignores a newer `gitRevision` while it waits. If a component stays broken,
push the fix, then stop the sync that waits for it. Argo CD starts over with what's in Git.

1. Stop the sync of `cluster`:

   ```bash
   kubectl --namespace argocd patch application cluster --type merge \
     --patch '{"status": {"operationState": {"phase": "Terminating"}}}'
   ```

2. See which layer is still syncing:

   ```bash
   kubectl --namespace argocd get applications cluster root-core root-platform --output custom-columns='NAME:.metadata.name,SYNC:.status.operationState.phase'
   ```

3. If `root-core` or `root-platform` still says `Running` after a few minutes, stop it with the command from step 1, with its
   name in place of `cluster`.

## From v0.17 or earlier

These steps are only for a cluster that lists `openeverest`. OpenEverest went from an alpha to 2.0.0, which can't upgrade
the alpha in place, so you replace it.

Warning: step 3 deletes every OpenEverest database and backup record in the cluster. Copy out the data you want to keep
first, for example with `pg_dump`.

1. Delete your `Instance`, `Backup`, `BackupStorage`, and `MonitoringDestination` objects, while the alpha still runs to
   clean up after them.
2. Raise `gitRevision`, then commit and push. `openeverest` and its provider report an error about `v1alpha1`, and the alpha
   keeps running.
3. Delete what the alpha leaves in the way, and Argo CD installs 2.0.0 on its next try:

   ```bash
   kubectl get customresourcedefinitions --output name | grep 'openeverest\.io$' | xargs kubectl delete
   kubectl delete validatingwebhookconfiguration openeverest-provider-cloudnative-pg.openeverest.io
   ```

4. Once both Applications are `Synced` and `Healthy`, delete the alpha's namespace. OpenEverest now runs in
   `openeverest-system`:

   ```bash
   kubectl delete namespace everest-system
   ```

Manifests for the alpha need changes too: every OpenEverest `apiVersion` ends in `v1`, and the provider is called
`cloudnative-pg`.

## From v0.16 or earlier

27 components left the catalog. [Add-ons that left the catalog](add-ons.md) lists them. If the cluster's file lists none of
them, there is nothing extra to do. If it still lists one, the new release reports an error that names it, and changes
nothing.

Note: Argo CD uninstalls a component as soon as you take it out of `components`. Move your data off a storage driver,
database, or secrets manager first.

1. Delete the resources you created for each one, while its controller still runs to clean up after them. Skip this for a
   tool you plan to keep.
2. Take them out of `components` in the same push that raises `gitRevision`, and their ExternalSecrets out of the cluster's
   folder. Argo CD uninstalls them.
3. To keep one, [install it from the cluster's own folder](add-ons.md) after the old one is gone. Its CRDs usually stay, and
   your resources with them.

Some setups need another choice:

- **`kube-prometheus-stack`:** list `victoria-metrics-k8s-stack` instead. It reads the same ServiceMonitors and rules, but
  starts with no history.
- **`rook`:** pick `longhorn` or `local-path-provisioner`, or set `defaultStorageClass` to run your own.
- **`csi-driver-nfs`, `democratic-csi`, `rook`, or `truenas-csi`:** these brought `snapshot-controller` along. List it under
  `components` in the same push to keep volume snapshots, unless the cluster has `longhorn` or `velero`.
- **`zot`:** first remove the registry mirrors from the Talos machine config.

## From v0.13 or earlier

Argo CD can't move the `cluster` Application by itself in these releases, and that Application owns Cilium, Argo CD, and the
other two layers. After you push the new `gitRevision`, run bootstrap from the new release one last time:

```bash
curl --fail --silent --show-error --location \
  https://raw.githubusercontent.com/jmreicha/kubernetes-platform/vX.Y.Z/scripts/bootstrap-cluster \
  | bash -s -- kubernetes/<name>/platform.yaml --no-wait
```

Push first, because the cluster follows the file in Git and undoes a bootstrap from a file that isn't pushed.

If you go back to one of these releases, everything stays installed, but `cluster` stays `OutOfSync`, and the next upgrade
needs bootstrap again.

## From v0.10 to v0.11 or later

Settings that only one component uses moved into its `components` entry. The new chart rejects the old keys, and names
what to write for each:

| Old key                          | Now                                                                                            |
| -------------------------------- | ---------------------------------------------------------------------------------------------- |
| `apiServerHost`, `apiServerPort` | `components.cilium.values`, as `k8sServiceHost` and `k8sServicePort`. Talos can leave both out |
| `lbIpPool`                       | `components.cilium.lbIpPool`                                                                   |
| `region`, `vpcId`                | `components.aws-load-balancer-controller.values`                                               |
| `domain`                         | List `external-dns`, with the zone in `values.domainFilters`                                   |
| `kubernetesVersion`              | Remove it. Nothing on the cluster read it                                                      |
| `coreOnly`                       | Remove it. It hid any platform component you listed, so first take out the ones you don't want |

`kubechecks` is gone too. Take it out of `components`, and its ExternalSecret out of the cluster's folder. Argo CD
uninstalls it.

Note: rerun bootstrap **before** you push this time. The old chart reads the file too, and without the old keys it would
take away Cilium's API server address and your LoadBalancer addresses.

1. Change your local copy of the file, with the higher `gitRevision`.
2. Rerun bootstrap with `--no-wait` on that copy. The `cluster` Application reports an error, and changes nothing until
   the next step.
3. Commit and push. external-dns may be reinstalled along the way, and its records stay.

The other two setups differ:

- **`valuesRepo` without `gitRevision`:** change the file after `main` moves. Until then the cluster reports an error
  and changes nothing.
- **File in this repo:** change it in the commit that brings the new release.

### Go back to v0.10

The old chart ignores the settings that moved, so Cilium would lose its API server address. Restore the file from before
the upgrade, lower `gitRevision` in the same commit, and push it. Only then rerun bootstrap with `--no-wait`.

## From v0.9 or earlier

Upgrade to v0.10.1 first. The [README of v0.10.1](https://github.com/jmreicha/kubernetes-platform/blob/v0.10.1/README.md#common-changes)
has those steps. Then follow the ones from v0.10.

## Next steps

- [Change the cluster's components](change-components.md)
