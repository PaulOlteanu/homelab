locals {
  pbs_nodes = local.hosts.pbs

  pbs_cross_node = {
    pbs-2 = {
      source_node     = "titan1"
      exclude_pbs_key = "pbs-1"
      schedule        = "*-*-* 04:00:00"
    }
    pbs-1 = {
      source_node     = "titan2"
      exclude_pbs_key = "pbs-2"
      schedule        = "*-*-* 04:30:00"
    }
  }
}

module "pbs" {
  for_each = local.pbs_nodes
  source   = "./modules/debian-vm"

  name            = each.key
  node_name       = each.value.node
  vm_id           = each.value.vm_id
  image_id        = proxmox_download_file.debian_13_cloud[each.value.node].id
  ssh_public_keys = local.ssh_public_keys

  ip_address      = "${each.value.ip}/24"
  gateway         = "192.168.0.1"
  dns_servers     = ["192.168.0.1"]
  cores           = 2
  memory          = 2048
  disk_size       = 16
  prevent_destroy = true

  extra_disks = [
    {
      interface = "scsi1"
      size      = 250
    }
  ]
}

moved {
  from = proxmox_virtual_environment_file.pbs_cloud_init["pbs-1"]
  to   = module.pbs["pbs-1"].proxmox_virtual_environment_file.cloud_init
}

moved {
  from = proxmox_virtual_environment_file.pbs_cloud_init["pbs-2"]
  to   = module.pbs["pbs-2"].proxmox_virtual_environment_file.cloud_init
}

moved {
  from = proxmox_virtual_environment_vm.pbs["pbs-1"]
  to   = module.pbs["pbs-1"].proxmox_virtual_environment_vm.this
}

moved {
  from = proxmox_virtual_environment_vm.pbs["pbs-2"]
  to   = module.pbs["pbs-2"].proxmox_virtual_environment_vm.this
}

resource "proxmox_storage_pbs" "this" {
  for_each = local.pbs_cross_node

  id                      = each.key
  nodes                   = [each.value.source_node]
  server                  = local.pbs_nodes[each.key].ip
  datastore               = "backups"
  username                = "pve-backup@pbs"
  password                = var.pbs_backup_password
  encryption_key          = lookup(var.pbs_encryption_keys, each.key, null)
  generate_encryption_key = contains(keys(var.pbs_encryption_keys), each.key) ? null : true
  fingerprint             = var.pbs_fingerprints[each.key]

  depends_on = [module.pbs]
}

resource "proxmox_backup_job" "nightly" {
  for_each = local.pbs_cross_node

  id       = "${each.value.source_node}-nightly"
  node     = each.value.source_node
  storage  = proxmox_storage_pbs.this[each.key].id
  schedule = each.value.schedule
  mode     = "snapshot"
  all      = true
  exclude  = [tostring(local.pbs_nodes[each.value.exclude_pbs_key].vm_id)]
}
