locals {
  ssh_public_keys = jsondecode(file("${path.root}/../ssh-keys.json"))
  hosts           = jsondecode(file("${path.root}/../hosts.json"))
  nodes           = coalesce(var.nodes, keys(local.hosts.proxmox))
}

variable "proxmox_endpoint" {
  description = "Proxmox URL (defaults to titan1 from hosts.json)"
  type        = string
  default     = null
}

variable "proxmox_api_token" {
  description = "Proxmox API token in user@realm!tokenid=secret format"
  type        = string
  sensitive   = true
}

variable "nodes" {
  description = "Proxmox cluster node names (defaults to proxmox keys in hosts.json)"
  type        = list(string)
  default     = null
}

variable "pbs_backup_password" {
  description = "Password for the least-privilege pve-backup@pbs user"
  type        = string
  sensitive   = true
}

variable "pbs_fingerprints" {
  description = "TLS certificate fingerprints for pbs-1 and pbs-2"
  type        = map(string)
}

variable "pbs_encryption_keys" {
  description = "Optional client-side PBS encryption keys (JSON key contents) keyed by pbs-1/pbs-2, e.g. from bws"
  type        = map(string)
  sensitive   = true
  default     = {}
}

variable "state_encryption_passphrase" {
  description = "Passphrase for OpenTofu AES-GCM state encryption (min 16 chars)"
  type        = string
  sensitive   = true
}

variable "cloudflare_api_token" {
  description = "Cloudflare API token for DNS and Zero Trust / Cloudflare One"
  type        = string
  sensitive   = true
}

variable "cloudflare_account_id" {
  description = "Cloudflare account ID"
  type        = string
}

variable "cloudflare_zone_id" {
  description = "Cloudflare zone ID for paulolteanu.ca"
  type        = string
}
