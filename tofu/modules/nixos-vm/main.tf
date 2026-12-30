locals {
  # Bootstrap cloud-init for nixos-anywhere (wiped on install)
  bootstrap_cloud_init = {
    hostname       = var.name
    ssh_pwauth     = false
    package_update = true

    users = [
      {
        name                = "root"
        ssh_authorized_keys = var.ssh_public_keys
      }
    ]

    packages = ["qemu-guest-agent"]
    runcmd   = ["systemctl enable --now qemu-guest-agent"]
  }

  target_ip = (
    var.ip_address == "dhcp"
    ? try(
      [
        for ip in flatten(proxmox_virtual_environment_vm.this.ipv4_addresses) :
        ip if ip != "127.0.0.1" && !startswith(ip, "169.254.")
      ][0],
      null
    )
    : split("/", var.ip_address)[0]
  )
}

resource "proxmox_virtual_environment_file" "bootstrap_cloud_init" {
  content_type = "snippets"
  datastore_id = "local"
  node_name    = var.node_name

  source_raw {
    file_name = "${var.name}-bootstrap-cloud-init.yaml"
    data      = "#cloud-config\n${yamlencode(local.bootstrap_cloud_init)}"
  }
}

resource "proxmox_virtual_environment_vm" "this" {
  name      = var.name
  node_name = var.node_name
  vm_id     = var.vm_id
  on_boot   = var.on_boot
  bios      = "ovmf"
  machine   = "q35"

  operating_system {
    type = "l26"
  }

  efi_disk {
    datastore_id      = "local-lvm"
    type              = "4m"
    pre_enrolled_keys = false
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

  # Keep floating == dedicated by default so virtio-balloon reports accurate guest
  # RAM without shrinking; set min_memory < memory on bursty VMs to allow ballooning.
  memory {
    dedicated = var.memory
    floating  = coalesce(var.min_memory, var.memory)
  }

  scsi_hardware = "virtio-scsi-single"

  disk {
    datastore_id = "local-lvm"
    import_from  = var.bootstrap_image_id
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

    user_data_file_id = proxmox_virtual_environment_file.bootstrap_cloud_init.id
  }

  lifecycle {
    prevent_destroy = var.prevent_destroy

    precondition {
      condition     = fileexists("${path.root}/../nixos/secrets/host-keys/${var.name}.yaml")
      error_message = "Missing nixos/secrets/host-keys/${var.name}.yaml. Run 'just sops-gen-host-key ${var.name}' before planning/applying."
    }

    ignore_changes = [
      initialization,
      disk[0].import_from,
    ]
  }
}

resource "terraform_data" "nixos_install" {
  triggers_replace = [proxmox_virtual_environment_vm.this.id]

  provisioner "local-exec" {
    command = "${path.root}/../scripts/nixos-install.sh"
    environment = {
      VM_NAME         = var.name
      TARGET_IP       = coalesce(local.target_ip, "")
      FLAKE_REF       = "${path.root}/${var.flake_ref}"
      BUILD_ON_REMOTE = tostring(var.build_on_remote)
    }
  }
}
