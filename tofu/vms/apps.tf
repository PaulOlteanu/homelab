module "apps" {
  source = "../modules/nixos-vm"

  name               = "apps"
  node_name          = var.vms["apps"].node
  vm_id              = var.vms["apps"].vm_id
  flake_ref          = "..#apps"
  bootstrap_image_id = var.bootstrap_image_ids[var.vms["apps"].node]
  ssh_public_keys    = var.ssh_public_keys

  vlan_id         = var.vms["apps"].vlan
  ip_address      = "${var.vms["apps"].ip}/24"
  gateway         = var.vms["apps"].gateway
  dns_servers     = [var.vms["apps"].gateway]
  cores           = 4
  memory          = 8192
  min_memory      = 2048
  disk_size       = 100
  build_on_remote = false
}
