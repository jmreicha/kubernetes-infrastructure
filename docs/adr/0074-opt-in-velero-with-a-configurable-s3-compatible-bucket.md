---
number: 74
title: Opt-in Velero with a configurable S3-compatible bucket
status: accepted
date: 2026-12-24
tags:
  - storage
---

# Opt-in Velero with a configurable S3-compatible bucket

## Context and Problem Statement

Nothing here backs up cluster objects or volumes off the cluster. Volume snapshots (ADR 72) live on
the same storage as the data. Not every cluster has a place for backups yet, and the ones that do
won't all use AWS S3.

## Considered Options

- Opt-in Velero, one S3-compatible bucket set per cluster, volume data copied into it
- Velero with CSI snapshots only
- Longhorn's own backups
- An in-cluster object store as the backup target

## Decision Outcome

Chosen option: opt-in `velero` in the platform layer. `velero.bucket` and `velero.region` are
required, `velero.s3Url` points it at a store other than AWS S3, and `velero.schedule` turns on a
backup of every namespace. Each cluster writes under its own name in the bucket. On EKS with AWS S3
it signs in through Pod Identity. Everywhere else it uses a credentials file from 1Password.

Velero snapshots volumes through CSI, then its node agent copies the data into the bucket. Snapshots
alone would be lost with the storage. Longhorn's backups cover only Longhorn volumes and no cluster
objects. An object store in the same cluster would be lost along with it.

Velero needs one labelled VolumeSnapshotClass per CSI driver, so its entry adds one for the driver
behind the default StorageClass: EBS, DigitalOcean, Longhorn, or Rook Ceph.

We stay on Velero 1.18, with the matching 1.14 AWS plugin.

### Consequences

- Good, because a backup survives losing the cluster and its storage.
- Good, because moving to another store changes values, not the catalog.
- Bad, because the repository password encrypts volume data only. Kubernetes objects, Secrets
  included, are readable by anyone who can read the bucket, so restrict it and encrypt it.
- Bad, because losing the repository password makes the volume backups unreadable, and it can't
  change after the first backup.
- Bad, because volumes on local-path, `nfs-csi`, `iscsi`, or your own StorageClass get no snapshot
  class. Annotate their pods with `backup.velero.io/backup-volumes` to copy the files instead.
- Bad, because the node agent reads volumes through host paths, so `velero` is a privileged
  namespace, and the Velero server is cluster-admin.
- Bad, because Velero can report a backup as completed after a volume failed
  (velero-io/velero#10932). The alert on the last backup's status can't see that, so test restores.
