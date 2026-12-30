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

  # Keep floating == dedicated (Proxmox UI default) so the virtio-balloon device
  # reports accurate guest RAM usage without dynamically shrinking memory.
  memory {
    dedicated = var.memory
    floating  = var.memory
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
    ignore_changes = [
      initialization,
      disk[0].import_from,
    ]
  }
}

resource "terraform_data" "nixos_install" {
  triggers_replace = [proxmox_virtual_environment_vm.this.id]

  provisioner "local-exec" {
    interpreter = ["bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      target_ip="${coalesce(local.target_ip, "")}"
      if [ -z "$target_ip" ]; then
        echo "ERROR: Could not determine target IP for ${var.name}" >&2
        exit 1
      fi

      ready=0
      for i in $(seq 1 30); do
        if ssh -o BatchMode=yes -o ConnectTimeout=2 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "root@$target_ip" true 2>/dev/null; then
          ready=1
          break
        fi
        sleep 2
      done

      if [ "$ready" -ne 1 ]; then
        echo "ERROR: Timed out waiting for SSH on root@$target_ip" >&2
        exit 1
      fi

      nix run "${path.root}/..#nixos-anywhere" -- \
        --flake "${path.root}/${var.flake_ref}" \
        ${var.build_on_remote ? "--build-on remote" : ""} \
        --target-host "root@$target_ip"
    EOT
  }
}
