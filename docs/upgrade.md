# Upgrade a cluster

Move a cluster to a newer release. These steps are for a cluster that sets `gitRevision`. One without it follows
`main`, and upgrades by itself when a change merges.

## Prerequisites

- The [release notes](https://github.com/jmreicha/kubernetes-platform/releases) for every release you skip. A title
  with `!`, such as `feat!:`, changes what the cluster's file accepts. Look for its section on this page first, because
  the order of the steps can differ.
- The tools and access that [bootstrap needs](bring-up-a-cluster.md#prerequisites).

## Upgrade

1. Raise `gitRevision` in the cluster's file, then commit and push. This moves the core and platform layers.

2. Rerun bootstrap from the new release:

   ```bash
   curl --fail --silent --show-error --location \
     https://raw.githubusercontent.com/jmreicha/kubernetes-platform/vX.Y.Z/scripts/bootstrap-cluster \
     | bash -s -- kubernetes/<name>/platform.yaml --no-wait
   ```

   This moves the `cluster` Application, which owns Cilium, Argo CD, and the other two layers. Raising `gitRevision`
   alone never does that.

## Verify

```bash
kubectl --namespace argocd get applications
```

Every Application should say `Synced` and `Healthy`. An Application that reports an error about the file hasn't changed
anything. Fix what the message names, and push again.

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
