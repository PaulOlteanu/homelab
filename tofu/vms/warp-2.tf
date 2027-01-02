module "warp-2" {
  source = "../modules/nixos-vm"

  name               = "warp-2"
  node_name          = var.vms["warp-2"].node
  vm_id              = var.vms["warp-2"].vm_id
  flake_ref          = "..#warp-2"
  bootstrap_image_id = var.bootstrap_image_ids[var.vms["warp-2"].node]
  ssh_public_keys    = var.ssh_public_keys

  vlan_id     = var.vms["warp-2"].vlan
  ip_address  = "${var.vms["warp-2"].ip}/24"
  gateway     = var.vms["warp-2"].gateway
  dns_servers = [var.vms["warp-2"].gateway]
  cores       = 1
  memory      = 1024
  min_memory  = 512
  disk_size   = 16
}
