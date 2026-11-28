variable "truenas_endpoint" {
  description = "TrueNAS API WebSocket endpoint. Defaults to wss://<nas_address>/api/current from network.json."
  type        = string
  default     = null
}

variable "truenas_api_key" {
  description = "API key for the TrueNAS provider. Supply via TF_VAR_truenas_api_key from homelab-secrets/truenas.yaml (sops exec-env)."
  type        = string
  sensitive   = true
}

variable "truenas_insecure" {
  description = "Skip TLS verification only if the NAS uses a self-signed certificate."
  type        = bool
  default     = false
}

variable "truenas_alert_attributes" {
  description = "Private Telegram alert JSON keyed by telegram, including type, bot_token, and chat_ids. Supply via TF_VAR_truenas_alert_attributes from homelab-secrets/truenas.yaml (sops exec-env)."
  type        = map(string)
  sensitive   = true

  validation {
    condition     = contains(keys(var.truenas_alert_attributes), "telegram")
    error_message = "Supply the existing Telegram target's attributes through a private input."
  }
}
