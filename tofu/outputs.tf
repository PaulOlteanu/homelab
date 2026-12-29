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
    grafana_url = "http://${module.o11y.name}.local:3000"
  }
}

output "pbs_encryption_keys" {
  description = "Generated PBS client-side encryption keys (store in Bitwarden / bws)"
  sensitive   = true
  value = {
    for k, s in proxmox_storage_pbs.this : k => s.generated_encryption_key
  }
}
