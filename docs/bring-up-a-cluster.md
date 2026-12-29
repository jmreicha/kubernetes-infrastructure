# Bring up a cluster

Take a fresh cluster to one that Argo CD manages. You do this once per cluster. It's safe to run again.

These steps keep the cluster's file in a repo of your own, because Argo CD then also syncs the other manifests beside
it, such as the ExternalSecrets that components need.

## Prerequisites

- A fresh cluster, and a kubectl context with cluster-admin on it.
  - **Talos:** turn off kube-proxy and flannel in the machine config. Cilium replaces both, and bootstrap stops if it
    finds either.
  - **Your own CNI:** install it first, and keep kube-proxy unless your CNI replaces it.
- Credentials and an access token for a
  [1Password Connect server](https://developer.1password.com/docs/connect/), both stored in 1Password. The cluster runs
  the server itself.
- The [1Password CLI](https://developer.1password.com/docs/cli/) (`op`), signed in.
- `git`, `helm`, `kubectl`, `yq`, and `conftest` on your `PATH`. In a checkout of this repo, `scripts/bootstrap`
  installs all but `git` through [mise](https://mise.jdx.dev).

## Write the cluster's file

1. Create a folder named after the cluster in your repo, such as `kubernetes/<name>/`.

2. Copy the closest example into it as `platform.yaml` or `values.yaml`. Keep only one of the two names in the folder,
   because Argo CD would sync the other as a manifest:

   - [`<provider>-minimal.yaml`](../examples/) is the smallest valid file for `eks`, `baremetal`, or `doks`. Start here.
   - `<provider>-complete.yaml` shows every setting and component that the provider supports, to copy from.
   - `baremetal-rook.yaml` is the minimal bare metal file, with Rook Ceph as the default storage.

3. Set `clusterName` to the folder's name, and replace the addresses and the `op://` references. The file holds
   references only, never secret values.

4. Add the release to run, and where the file lives:

   ```yaml
   gitRevision: vX.Y.Z
   valuesRepo:
     url: https://github.com/<owner>/<repo>.git
     path: kubernetes/<name>/platform.yaml
     revision: main
   ```

   Without `gitRevision`, the cluster follows this repo's `main` and gets every change as it merges.

5. For a private repo, add a reference to a read-only token. Give each cluster its own token, so you can revoke one
   alone:

   ```yaml
   secretRefs:
     valuesRepoToken: op://<vault>/<name>-argocd/token
   ```

## Add the Secrets your components need

Bootstrap seeds only the 1Password Connect credentials, its token, and the `valuesRepo` token. Every other Secret, such
as Grafana's admin password, comes from an ExternalSecret in the cluster's folder.

1. Copy `cluster-secret-store.yaml` from [`examples/config/`](../examples/config/) into the folder, and set its vault.
2. Copy the file for each component you list that has one. Keep the Secret's name, namespace, and keys, because the
   component reads exactly those.

## Bootstrap

1. Commit and push the folder. Argo CD reads it from Git, not from your machine.

2. Check that kubectl points at the right cluster:

   ```bash
   kubectl config current-context
   ```

3. Run the bootstrap script from the same release as `gitRevision`:

   ```bash
   curl --fail --silent --show-error --location \
     https://raw.githubusercontent.com/jmreicha/kubernetes-platform/vX.Y.Z/scripts/bootstrap-cluster \
     | bash -s -- kubernetes/<name>/platform.yaml
   ```

   It checks the file, installs Cilium and Argo CD, seeds the Secrets, and hands over to Argo CD. Then it waits up to 30
   minutes for each layer, and names any Application that isn't healthy. Add `--no-wait` to return after the handover.

## Verify

```bash
kubectl --namespace argocd get applications
```

Every Application should say `Synced` and `Healthy`. `root-platform` has nothing in it until you list a platform
component. If one is stuck, `kubectl --namespace argocd describe application <name>` shows why. A missing Secret is a
common cause.

## Optional: name the vault when you run bootstrap

Write a reference's vault as `${OP_VAULT}`, such as `op://${OP_VAULT}/<item>/<field>`, and set `OP_VAULT` when you run
bootstrap. One file then works with a different vault per environment.

## Optional: let Talos install Cilium

A Talos cluster without a CNI has no ready nodes until bootstrap runs. To have Talos install Cilium itself:

1. Render the patch from a checkout of this repo at the same release, and apply it to the machine config:

   ```bash
   mise exec -- scripts/talos-cilium-patch <path to the cluster's file> >cilium-patch.yaml
   ```

2. Run bootstrap. It finds Cilium and leaves it for Argo CD to adopt.

3. Remove the inline manifest from the machine config. Otherwise `talosctl upgrade-k8s` applies it again, and undoes
   later Cilium upgrades.

## Optional: keep the file in this repo

In a checkout where you can push to this repo, save the file as `clusters/<name>.yaml` and leave out `valuesRepo`. Push
it, then run `mise exec -- scripts/bootstrap-cluster clusters/<name>.yaml`. Argo CD then syncs no folder of extra
manifests, so you create the components' Secrets yourself.

## Next steps

- [Change the cluster's components](change-components.md)
- [Upgrade the cluster](upgrade.md)
- [Component catalog](catalog.md)
