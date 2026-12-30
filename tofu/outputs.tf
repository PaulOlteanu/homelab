output "pbs" {
  description = "Proxmox Backup Server VMs"
  value = {
    for k, v in local.pbs_nodes : k => {
      node  = v.node
      vm_id = v.vm_id
      ip    = v.ip
      url   = "https://${v.ip}:8007"
    }
  }
}

output "o11y" {
  description = "Observability VM"
  value       = module.vms.o11y
}

output "edge" {
  description = "Edge VM (Traefik + Cloudflare Mesh)"
  value       = module.vms.edge
}

output "builder" {
  description = "NixOS remote builder & Harmonia binary cache VM"
  value       = module.vms.builder
}

output "apps" {
  description = "Homelab apps VM (Homepage dashboard)"
  value       = module.vms.apps
}

output "pbs_encryption_keys" {
  description = "Generated PBS client-side encryption keys (store in Bitwarden / bws)"
  sensitive   = true
  value = {
    for k, s in proxmox_storage_pbs.this : k => s.generated_encryption_key
  }
}

output "warp_connector_token" {
  description = "Cloudflare Mesh (WARP Connector) token for edge VM (encrypt with sops)"
  sensitive   = true
  value       = data.cloudflare_zero_trust_tunnel_warp_connector_token.edge.token
}
