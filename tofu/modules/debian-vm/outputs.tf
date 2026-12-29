output "vm_id" {
  value = proxmox_virtual_environment_vm.this.vm_id
}

output "name" {
  value = proxmox_virtual_environment_vm.this.name
}

output "ip_address" {
  value = try(
    [
      for ip in flatten(proxmox_virtual_environment_vm.this.ipv4_addresses) :
      ip if ip != "127.0.0.1" && !startswith(ip, "169.254.")
    ][0],
    null
  )
}
