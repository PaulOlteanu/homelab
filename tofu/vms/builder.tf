module "builder" {
  source = "../modules/nixos-vm"

  name               = "builder"
  node_name          = var.vms["builder"].node
  vm_id              = var.vms["builder"].vm_id
  flake_ref          = "..#builder"
  bootstrap_image_id = var.bootstrap_image_ids[var.vms["builder"].node]
  ssh_public_keys    = var.ssh_public_keys

  vlan_id         = var.vms["builder"].vlan
  ip_address      = "${var.vms["builder"].ip}/24"
  gateway         = var.vms["builder"].gateway
  dns_servers     = [var.vms["builder"].gateway]
  cores           = 4
  memory          = 8192
  min_memory      = 2048
  disk_size       = 60
  build_on_remote = true # bootstraps itself before remote builder is available
}
