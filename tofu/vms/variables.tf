variable "vms" {
  description = "VM definitions from hosts.json"
  type        = any
}

variable "ssh_public_keys" {
  type = list(string)
}

variable "bootstrap_image_ids" {
  description = "Map of Proxmox node name to downloaded Debian cloud image ID"
  type        = map(string)
}
