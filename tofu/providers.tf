provider "proxmox" {
  endpoint  = coalesce(var.proxmox_endpoint, "https://${local.hosts.proxmox.titan1.ip}:8006/")
  api_token = var.proxmox_api_token
  insecure  = true

  ssh {
    agent    = true
    username = "root"
  }
}
