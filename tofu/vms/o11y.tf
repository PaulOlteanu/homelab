module "o11y" {
  source = "../modules/nixos-vm"

  name               = "o11y"
  node_name          = var.vms["o11y"].node
  vm_id              = var.vms["o11y"].vm_id
  flake_ref          = "..#o11y"
  bootstrap_image_id = var.bootstrap_image_ids[var.vms["o11y"].node]
  ssh_public_keys    = var.ssh_public_keys

  vlan_id         = var.vms["o11y"].vlan
  ip_address      = "${var.vms["o11y"].ip}/24"
  gateway         = var.vms["o11y"].gateway
  dns_servers     = [var.vms["o11y"].gateway]
  cores           = 2
  memory          = 4096
  disk_size       = 100
  prevent_destroy = true
}
