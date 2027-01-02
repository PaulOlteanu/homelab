output "o11y" {
  value = {
    vm_id      = module.o11y.vm_id
    ip_address = module.o11y.ip_address
  }
}

output "edge" {
  value = {
    vm_id      = module.edge.vm_id
    ip_address = module.edge.ip_address
  }
}

output "builder" {
  value = {
    vm_id      = module.builder.vm_id
    ip_address = module.builder.ip_address
  }
}

output "apps" {
  value = {
    vm_id      = module.apps.vm_id
    ip_address = module.apps.ip_address
  }
}

output "warp-1" {
  value = {
    vm_id      = module.warp-1.vm_id
    ip_address = module.warp-1.ip_address
  }
}

output "warp-2" {
  value = {
    vm_id      = module.warp-2.vm_id
    ip_address = module.warp-2.ip_address
  }
}
