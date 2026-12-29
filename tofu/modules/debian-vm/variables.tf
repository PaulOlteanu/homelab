variable "name" {
  type = string
}

variable "node_name" {
  type = string
}

variable "vm_id" {
  type = number
}

variable "ip_address" {
  description = "Static IP in CIDR notation (e.g. 192.168.0.220/24) or 'dhcp'"
  type        = string
  default     = "dhcp"
}

variable "image_id" {
  description = "ID of the downloaded cloud image on the target node"
  type        = string
}

variable "ssh_public_keys" {
  type = list(string)
}

variable "cores" {
  type    = number
  default = 2
}

variable "memory" {
  description = "Memory in MiB"
  type        = number
  default     = 2048
}

variable "disk_size" {
  description = "OS disk size in GiB"
  type        = number
  default     = 20
}

variable "gateway" {
  type    = string
  default = "192.168.0.1"
}

variable "dns_servers" {
  type    = list(string)
  default = ["192.168.0.1"]
}

variable "vlan_id" {
  type    = number
  default = null
}

variable "on_boot" {
  type    = bool
  default = true
}

variable "extra_packages" {
  type    = list(string)
  default = []
}

variable "extra_runcmd" {
  type    = list(string)
  default = []
}
