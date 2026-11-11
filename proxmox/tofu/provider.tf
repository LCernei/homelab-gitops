provider "proxmox" {
  endpoint  = var.proxmox_endpoint
  api_token = var.proxmox_api_token
  insecure  = var.proxmox_insecure

  # The provider uses SSH to upload the Cloud-Init snippet to PVE storage.
  # Keep the private key in your local SSH agent; it does not belong in Git.
  ssh {
    agent    = true
    username = "root"
  }
}
