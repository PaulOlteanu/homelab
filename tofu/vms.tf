module "o11y" {
  source = "./modules/nixos-vm"

  name               = "o11y"
  node_name          = local.hosts.vms["o11y"].node
  vm_id              = local.hosts.vms["o11y"].vm_id
  flake_ref          = "..#o11y"
  bootstrap_image_id = proxmox_download_file.debian_13_cloud[local.hosts.vms["o11y"].node].id
  ssh_public_keys    = local.ssh_public_keys

  vlan_id     = local.hosts.vms["o11y"].vlan
  ip_address  = "${local.hosts.vms["o11y"].ip}/24"
  gateway     = "10.0.10.1"
  dns_servers = ["10.0.10.1"]
  cores       = 2
  memory      = 4096
  disk_size   = 100
}

module "edge" {
  source = "./modules/nixos-vm"

  name               = "edge"
  node_name          = local.hosts.vms["edge"].node
  vm_id              = local.hosts.vms["edge"].vm_id
  flake_ref          = "..#edge"
  bootstrap_image_id = proxmox_download_file.debian_13_cloud[local.hosts.vms["edge"].node].id
  ssh_public_keys    = local.ssh_public_keys

  vlan_id     = local.hosts.vms["edge"].vlan
  ip_address  = "${local.hosts.vms["edge"].ip}/24"
  gateway     = "10.0.10.1"
  dns_servers = ["10.0.10.1"]
  cores       = 1
  memory      = 1024
  disk_size   = 16
}
