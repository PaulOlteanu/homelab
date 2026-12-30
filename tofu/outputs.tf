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
  value = {
    vm_id       = module.o11y.vm_id
    ip_address  = module.o11y.ip_address
    grafana_url = "https://grafana.${local.lab_domain}"
  }
}

output "edge" {
  description = "Edge VM (Traefik + Cloudflare Mesh)"
  value = {
    vm_id      = module.edge.vm_id
    ip_address = module.edge.ip_address
    urls = {
      grafana = "https://grafana.lab.paulolteanu.ca"
      titan1  = "https://titan1.lab.paulolteanu.ca"
      titan2  = "https://titan2.lab.paulolteanu.ca"
      pbs1    = "https://pbs1.lab.paulolteanu.ca"
      pbs2    = "https://pbs2.lab.paulolteanu.ca"
    }
  }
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
