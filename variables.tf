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

variable "flux_git_identity" {
  type        = string
  description = "Private SSH deploy key Flux uses for the flux repo on GitLab (needs write access for image automation)"
  sensitive   = true
}

variable "flux_git_identity_pub" {
  type        = string
  description = "Public half of flux_git_identity"
}

variable "flux_git_known_hosts" {
  type        = string
  description = "known_hosts lines for gitlab.com"
}

variable "sops_age_key" {
  type        = string
  description = "age private key that decrypts the SOPS secrets in the flux repo"
  sensitive   = true
}
