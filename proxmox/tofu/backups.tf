# VM backups to Proxmox Backup Server. PBS placement is still open
# (docs/proxmox-reinstall-plan.md); until PBS exists, leave `pbs` null and
# nothing here is created.

variable "pbs" {
  description = "PBS connection: server (address or DNS name), datastore, username (user@realm or token id), certificate fingerprint. Null disables PBS storage and the backup job."
  type = object({
    server      = string
    datastore   = string
    username    = string
    fingerprint = string
  })
  default = null
}

variable "pbs_password" {
  description = "PBS password or token secret for var.pbs.username. Supply via TF_VAR_pbs_password from homelab-secrets/proxmox.yaml."
  type        = string
  sensitive   = true
  default     = null
}

# --- Desired state ---

resource "proxmox_storage_pbs" "pbs" {
  count = var.pbs == null ? 0 : 1

  id          = "pbs"
  server      = var.pbs.server
  datastore   = var.pbs.datastore
  username    = var.pbs.username
  password    = var.pbs_password
  fingerprint = var.pbs.fingerprint
  content     = ["backup"]
  nodes       = []
}

# Nightly snapshot-mode backup of all guests. VM 200's app data disk (scsi1) is
# included; PBS deduplicates, and restic covers file-level app restores.
resource "proxmox_backup_job" "nightly" {
  count = var.pbs == null ? 0 : 1

  id       = "nightly"
  comment  = "All guests to PBS (homelab-gitops proxmox/tofu/backups.tf)"
  schedule = "02:30"
  storage  = proxmox_storage_pbs.pbs[0].id
  all      = true
  mode     = "snapshot"
  enabled  = true

  prune_backups = {
    keep-daily   = "7"
    keep-weekly  = "4"
    keep-monthly = "3"
  }
}
