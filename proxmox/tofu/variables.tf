variable "proxmox_endpoint" {
  description = "Proxmox VE API base URL, for example https://<pve-address>:8006/"
  type        = string
}

variable "proxmox_api_token" {
  description = "Dedicated Proxmox API token in user@realm!tokenid=secret format."
  type        = string
  sensitive   = true
}

variable "proxmox_insecure" {
  description = "Whether to skip TLS certificate verification. Prefer trusting the PVE certificate instead."
  type        = bool
  default     = false
}

variable "proxmox_node_name" {
  description = "Existing Proxmox node that owns the VMs."
  type        = string
  default     = "gmktecpve"
}
