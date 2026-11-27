variable "proxmox_endpoint" {
  description = "Proxmox VE API base URL. Defaults to https://<pve_address>:8006/ from homelab-secrets/network.json."
  type        = string
  default     = null
}

variable "proxmox_api_token" {
  description = "API token in user@realm!tokenid=secret format (tofu@pve!tofu=..., created by proxmox/install/first-boot.sh). Supply via TF_VAR_proxmox_api_token from homelab-secrets/proxmox.yaml."
  type        = string
  sensitive   = true
}

variable "proxmox_insecure" {
  description = "Whether to skip TLS certificate verification. Needed until the laptop trusts the reinstalled host's self-signed CA."
  type        = bool
  default     = false
}

variable "proxmox_node_name" {
  description = "Proxmox node name (hostname set by proxmox/install/answer.toml)."
  type        = string
  default     = "pve"
}
