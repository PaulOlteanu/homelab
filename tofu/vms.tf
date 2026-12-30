module "vms" {
  source = "./vms"

  vms                 = local.hosts.vms
  ssh_public_keys     = local.ssh_public_keys
  bootstrap_image_ids = { for k, v in proxmox_download_file.debian_13_cloud : k => v.id }
}
