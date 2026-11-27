# Non-public network details (addresses, MACs) live in the private homelab-secrets
# repository, expected as a sibling checkout of this one. Missing file = plan error.
variable "private_network_file" {
  description = "Path to homelab-secrets/network.json. Defaults to the sibling checkout."
  type        = string
  default     = null
}

locals {
  network = jsondecode(file(coalesce(
    var.private_network_file,
    "${path.module}/../../../homelab-secrets/network.json",
  )))
}
