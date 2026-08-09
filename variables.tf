variable "proxmox_endpoint" {
  type        = string
  description = "Proxmox API endpoint URL (e.g. https://100.115.148.42:8006)"
}

variable "proxmox_api_token" {
  type        = string
  description = "Proxmox API token in format: user@realm!tokenid=secret"
  sensitive   = true
}

variable "ssh_public_key" {
  type        = string
  description = "SSH public key to inject into new containers"
}
