locals {
  cloud_init_config = {
    hostname         = var.name
    manage_etc_hosts = true
    ssh_pwauth       = false
    package_update   = true

    users = [
      {
        name                = "admin"
        groups              = ["sudo"]
        shell               = "/bin/bash"
        sudo                = "ALL=(ALL) NOPASSWD:ALL"
        ssh_authorized_keys = var.ssh_public_keys
      }
    ]

    packages = ["qemu-guest-agent"]
    runcmd   = ["systemctl enable --now qemu-guest-agent"]
  }
}

resource "proxmox_virtual_environment_file" "cloud_init" {
  content_type = "snippets"
  datastore_id = "local"
  node_name    = var.node_name

  source_raw {
    file_name = "${var.name}-cloud-init.yaml"
    data      = "#cloud-config\n${yamlencode(local.cloud_init_config)}"
  }
}

resource "proxmox_virtual_environment_vm" "this" {
  name      = var.name
  node_name = var.node_name
  vm_id     = var.vm_id
  on_boot   = var.on_boot

  operating_system {
    type = "l26"
  }

  agent {
    enabled = true
    timeout = "2m"
  }

  serial_device {}

  vga {
    type = "std"
  }

  cpu {
    cores = var.cores
    type  = "host"
  }

  # Keep floating == dedicated (Proxmox UI default) so the virtio-balloon device
  # reports accurate guest RAM usage without dynamically shrinking memory.
  memory {
    dedicated = var.memory
    floating  = var.memory
  }

  scsi_hardware = "virtio-scsi-single"

  disk {
    datastore_id = "local-lvm"
    import_from  = var.image_id
    interface    = "scsi0"
    iothread     = true
    discard      = "on"
    ssd          = true
    size         = var.disk_size
  }

  dynamic "disk" {
    for_each = var.extra_disks
    content {
      datastore_id = disk.value.datastore_id
      interface    = disk.value.interface
      iothread     = disk.value.iothread
      discard      = disk.value.discard
      ssd          = disk.value.ssd
      size         = disk.value.size
      file_format  = disk.value.file_format
    }
  }

  network_device {
    bridge  = "vmbr0"
    vlan_id = var.vlan_id
  }

  initialization {
    ip_config {
      ipv4 {
        address = var.ip_address
        gateway = var.ip_address == "dhcp" ? null : var.gateway
      }
    }

    dynamic "dns" {
      for_each = var.ip_address == "dhcp" ? [] : [1]
      content {
        servers = var.dns_servers
      }
    }

    user_data_file_id = proxmox_virtual_environment_file.cloud_init.id
  }

  lifecycle {
    prevent_destroy = var.prevent_destroy
    ignore_changes = [
      initialization[0].user_data_file_id,
      disk[0].import_from,
    ]
  }
}
