locals {
  proxmox_endpoint = coalesce(var.proxmox_endpoint, "https://${local.network.pve_address}:8006/")
}

provider "proxmox" {
  endpoint  = local.proxmox_endpoint
  api_token = var.proxmox_api_token
  insecure  = var.proxmox_insecure

  # The provider uses SSH as root for uploads the API cannot do (the Cloud-Init
  # snippet). The installer authorizes the laptop key for root (answer.toml);
  # keep that key in the local SSH agent.
  ssh {
    agent    = true
    username = "root"
  }
}
