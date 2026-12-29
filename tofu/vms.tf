module "o11y" {
  source = "./modules/nixos-vm"

  name               = "o11y"
  node_name          = "titan1"
  vm_id              = 220
  flake_ref          = "..#o11y"
  bootstrap_image_id = proxmox_download_file.debian_13_cloud["titan1"].id
  ssh_public_keys    = local.ssh_public_keys

  ip_address = "dhcp"
  cores      = 2
  memory     = 4096
  disk_size  = 100
}
