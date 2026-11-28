# Export TrueNAS configuration and storage metadata

Use this after configuration changes or before a recovery/adoption review. It records TrueNAS settings, ZFS properties, pool layout, and dataset root permissions. It does not back up file contents or every file's permissions, and does not replace application backups or ZFS replication.

The commands below run on the NAS unless marked otherwise. They read configuration without changing pools, datasets, permissions, or services. The `/tmp` files are temporary staging copies, not durable backups.

## 1. Download the system configuration

In TrueNAS 25.10, open **System → Advanced Settings → Manage Configuration → Download File**. Enable **Export Password Secret Seed** and save the download on your computer. Record the TrueNAS version and export date with it.

Preserve the complete downloaded archive. If extracted, retain both `freenas-v1.db` and `pwenc_secret`. The seed decrypts sensitive fields in the database; it does not encrypt the downloaded archive as a whole. Do not print these files, paste them into chat, or commit them to Git.

For Bitwarden Free, keep the export inside a password-encrypted 7z archive with AES-256 and encrypted filenames, store the archive outside the NAS, and keep its password in Bitwarden. Protected storage of the current export still needs confirmation. Keep any dataset encryption keys/passphrases separately if encryption is enabled.

## 2. Capture ZFS properties and pool layout

In the TrueNAS shell:

```sh
umask 077
mkdir -p /tmp/truenas-inventory
chmod 700 /tmp/truenas-inventory

sudo zfs get -r all data > /tmp/truenas-inventory/data-zfs-properties.txt
sudo zpool status -P data > /tmp/truenas-inventory/data-pool-status.txt
sudo zpool get all data > /tmp/truenas-inventory/data-pool-properties.txt
ls -l /dev/disk/by-id > /tmp/truenas-inventory/disk-by-id.txt
```

`zfs get` includes property sources, which distinguishes local overrides from inheritance and defaults. Pool status records topology and device paths; the by-ID listing helps correlate stable disk names. These are inventory inputs, not instructions to recreate the pool. Disk replacement or pool recreation still needs an explicit layout review.

## 3. Capture dataset root owners and ACLs

The current non-internal datasets all use POSIX ACLs. Capture their root permissions using numeric IDs:

```sh
sudo getfacl -pn \
  /mnt/data \
  /mnt/data/backups \
  /mnt/data/backups/containers \
  /mnt/data/backups/homeassistant \
  /mnt/data/media \
  /mnt/data/media/books \
  /mnt/data/media/documents \
  /mnt/data/media/movies \
  /mnt/data/users \
  /mnt/data/users/lc \
  > /tmp/truenas-inventory/data-dataset-acls.txt
```

This includes owners, groups, basic mode permissions, named POSIX ACL entries, and default ACLs where present. It is deliberately non-recursive. Add paths when introducing datasets. For a dataset using NFSv4 ACLs, capture its ACL through TrueNAS's `filesystem.getacl` API instead of relying on POSIX `getfacl`.

For only the two user dataset roots, the smaller command used during the initial review was:

```sh
sudo getfacl -pn /mnt/data/users /mnt/data/users/lc > /tmp/data-users-acls.txt
```

Check commands for errors before relying on their output; shell redirection can leave an empty or partial file if a command fails.

## 4. Copy the inventories off the NAS

On your local computer, using the SSH-enabled TrueNAS account:

```sh
scp -r lc@<nas-address>:/tmp/truenas-inventory ~/Downloads/
```

Replace `lc` if using a different account. Download the system configuration separately through the UI as described above. Store the configuration archive and inventories together in protected storage outside the NAS, with their capture date and TrueNAS version. Keep raw exports outside Git; the repository ignores the `truenas/inventory-exports/` staging directory if a local review copy is needed there.

## 5. Review before using OpenTofu

Compare the captured values with the [declared coverage](truenas-tofu-coverage.md). Preserve inherited properties and actual UID/GID values; do not infer ownership from a dataset name or a user-home path. These inventories can become stale after later changes.

Generate a fresh OpenTofu plan only after recovering API credentials and private notification inputs. Adoption should import existing objects with zero remote additions, updates, replacements, or destructions. Review the complete plan before any apply; exporting configuration does not authorize deployment or permission changes.

Official references: [TrueNAS configuration export/restore](https://www.truenas.com/docs/scale/25.10/scaletutorials/systemsettings/advanced/managesysconfig/), [OpenZFS dataset property inspection](https://openzfs.github.io/openzfs-docs/man/8/zfs-get.8.html).
