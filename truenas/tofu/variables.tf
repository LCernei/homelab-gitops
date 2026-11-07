variable "truenas_endpoint" {
  description = "TrueNAS API WebSocket endpoint."
  type        = string
  default     = "wss://<nas-address>/api/current"
}

variable "truenas_api_key" {
  description = "API key for the TrueNAS provider. Supply via TF_VAR_truenas_api_key."
  type        = string
  sensitive   = true
}

variable "truenas_insecure" {
  description = "Skip TLS verification only if the NAS uses a self-signed certificate."
  type        = bool
  default     = false
}
