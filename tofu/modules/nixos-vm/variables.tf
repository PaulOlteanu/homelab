variable "name" {
  type = string
}

variable "node_name" {
  type = string
}

variable "vm_id" {
  type = number
}

variable "flake_ref" {
  description = "NixOS flake target for nixos-anywhere, e.g. ..#o11y"
  type        = string
}

variable "bootstrap_image_id" {
  description = "Cloud image ID on the target node used solely to boot SSH for nixos-anywhere"
  type        = string
}

variable "ssh_public_keys" {
  type = list(string)
}

variable "ip_address" {
  description = "Bootstrap IP in CIDR notation (e.g. 192.168.0.220/24) or 'dhcp'"
  type        = string
  default     = "dhcp"
}

variable "gateway" {
  type    = string
  default = "192.168.0.1"
}

variable "dns_servers" {
  type    = list(string)
  default = ["192.168.0.1"]
}

variable "cores" {
  type    = number
  default = 2
}

variable "memory" {
  description = "Maximum/dedicated memory in MiB"
  type        = number
  default     = 2048
}

variable "min_memory" {
  description = "Minimum ballooned memory in MiB (defaults to memory, disabling dynamic shrinking)"
  type        = number
  default     = null
}

variable "disk_size" {
  description = "OS disk size in GiB"
  type        = number
  default     = 20
}

variable "extra_disks" {
  description = "Additional data disks attached to the VM"
  type = list(object({
    datastore_id = optional(string, "local-lvm")
    interface    = string
    size         = number
    file_format  = optional(string, "raw")
    iothread     = optional(bool, true)
    discard      = optional(string, "on")
    ssd          = optional(bool, true)
  }))
  default = []
}

variable "prevent_destroy" {
  description = "Prevent accidental destruction of stateful VMs"
  type        = bool
  default     = false
}

variable "vlan_id" {
  type    = number
  default = null
}

variable "on_boot" {
  type    = bool
  default = true
}

variable "build_on_remote" {
  description = "Build the NixOS closure on the target VM itself (only needed to bootstrap builder)"
  type        = bool
  default     = false
}
