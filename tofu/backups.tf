locals {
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

  depends_on = [proxmox_virtual_environment_vm.pbs]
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
