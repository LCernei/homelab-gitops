provider "truenas" {
  endpoint = coalesce(var.truenas_endpoint, "wss://${local.network.nas_address}/api/current")
  api_key  = var.truenas_api_key
  insecure = var.truenas_insecure
}
