module "edge" {
  source = "../modules/nixos-vm"

  name               = "edge"
  node_name          = var.vms["edge"].node
  vm_id              = var.vms["edge"].vm_id
  flake_ref          = "..#edge"
  bootstrap_image_id = var.bootstrap_image_ids[var.vms["edge"].node]
  ssh_public_keys    = var.ssh_public_keys

  vlan_id         = var.vms["edge"].vlan
  ip_address      = "${var.vms["edge"].ip}/24"
  gateway         = var.vms["edge"].gateway
  dns_servers     = [var.vms["edge"].gateway]
  cores           = 1
  memory          = 1024
  disk_size       = 16
  build_on_remote = false # 1 GiB RAM OOMs remote NixOS builds; build via workstation/builder
}
