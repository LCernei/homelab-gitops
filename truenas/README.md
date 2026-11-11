# TrueNAS recovery and configuration

The NAS is running TrueNAS SCALE 25.10.4. This directory records the observed storage layout and the intended recovery configuration. `inventory.yaml` is a human-readable inventory, not an apply-ready IaC module.

## Config export

After TrueNAS configuration changes, download a system configuration export from **System → Advanced Settings → Manage Configuration → Download File**. Select **Export Password Secret Seed** so encrypted settings can be restored on a replacement boot device. This export includes sensitive settings; encrypt it before adding it to Git. Store the decryption key outside both the repository and the NAS. If the pool uses encryption, preserve its recovery key separately as well.

The export restores TrueNAS settings. It does not back up files in the pool. Keep data protection tasks and independent data copies in place.

## GitHub and config export

The local Git repository's `origin` is `git@github.com:LCernei/homelab-gitops.git`. The config export must be encrypted before it is committed. Do not commit the plaintext export or its decryption key. The repository's visibility has not been confirmed from the available unauthenticated checks.

No valid encryption recipient has been confirmed yet. The GPG public key listed on the GitHub account was rejected as invalid, so no config export has been created or committed.

## IaC direction

Use versioned, readable definitions for the intended datasets, NFS exports, access lists, and snapshot schedules. The official `truenas/truenas` provider supports TrueNAS SCALE 25.10. Four existing media datasets and three NFS shares were imported into local OpenTofu state without remote changes. Container app data now lives in `data/containers`, with UID/GID 1000, mode 770, and a read/write NFS share. The data move is complete; a read-only comparison showed the five service directories only in the destination. The user reports applying the OpenTofu cleanup for the former empty dataset and share; a read-only check confirmed the dataset no longer exists. The old guest mount has been removed. The current share has no host/network allowlist. The app-data dataset is a recovery copy, not yet a verified backup. Add backup datasets and snapshot tasks only after their access and retention are decided.

The current four NFS shares have empty host and network allow-lists, which permits any client that can reach the NAS to request them. The containers app-data export is read/write. Unix mode `770` limits file access to UID/GID 1000, but the export itself is reachable by any client that can reach TrueNAS. Restrict exports to intended clients if this access model changes.
