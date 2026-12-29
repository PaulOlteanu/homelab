locals {
  pbs_nodes = local.hosts.pbs
}

resource "proxmox_virtual_environment_file" "pbs_cloud_init" {
  for_each = local.pbs_nodes

  content_type = "snippets"
  datastore_id = "local"
  node_name    = each.value.node

  source_raw {
    file_name = "${each.key}-cloud-init.yaml"
    data = "#cloud-config\n${yamlencode({
      hostname         = each.key
      manage_etc_hosts = true
      ssh_pwauth       = false
      package_update   = true

      users = [
        {
          name                = "admin"
          groups              = ["sudo"]
          shell               = "/bin/bash"
          sudo                = "ALL=(ALL) NOPASSWD:ALL"
          ssh_authorized_keys = local.ssh_public_keys
        }
      ]

      packages = [
        "qemu-guest-agent",
        "avahi-daemon",
        "libnss-mdns",
        "curl",
        "ca-certificates",
        "gnupg",
      ]

      runcmd = [
        "systemctl enable --now qemu-guest-agent avahi-daemon",
        "curl -fsSL https://enterprise.proxmox.com/debian/proxmox-release-trixie.gpg -o /etc/apt/trusted.gpg.d/proxmox-release-trixie.gpg",
        <<-EOT
          cat <<'EOF' > /etc/apt/sources.list.d/pbs-no-subscription.sources
          Types: deb
          URIs: http://download.proxmox.com/debian/pbs
          Suites: trixie
          Components: pbs-no-subscription
          Signed-By: /etc/apt/trusted.gpg.d/proxmox-release-trixie.gpg
          EOF
        EOT
        ,
        "apt-get update",
        "DEBIAN_FRONTEND=noninteractive apt-get install -y proxmox-backup-server",
        "rm -f /etc/apt/sources.list.d/pbs-enterprise.sources /etc/apt/sources.list.d/pbs-enterprise.list",
        <<-EOT
          DISK="/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi1"
          if ! blkid "$DISK"; then
            mkfs.ext4 -L pbs-backups "$DISK"
          fi
          mkdir -p /mnt/datastore/backups
          UUID=$(blkid -s UUID -o value "$DISK")
          grep -q "$UUID" /etc/fstab || echo "UUID=$UUID /mnt/datastore/backups ext4 defaults,noatime 0 2" >> /etc/fstab
          mount -a
        EOT
        ,
        <<-EOT
          if ! proxmox-backup-manager datastore list | grep -q "backups"; then
            proxmox-backup-manager datastore create backups /mnt/datastore/backups
          fi
          proxmox-backup-manager datastore update backups --gc-schedule "Sun 05:30"
          proxmox-backup-manager prune-job list | grep -q prune-backups || proxmox-backup-manager prune-job create prune-backups --store backups --schedule "Sun 05:00" --keep-daily 7 --keep-weekly 4
          proxmox-backup-manager verify-job list | grep -q verify-backups || proxmox-backup-manager verify-job create verify-backups --store backups --schedule "Sun 06:00" --ignore-verified true
        EOT
      ]
    })}"
  }
}

resource "proxmox_virtual_environment_vm" "pbs" {
  for_each = local.pbs_nodes

  name      = each.key
  node_name = each.value.node
  vm_id     = each.value.vm_id
  on_boot   = true

  operating_system {
    type = "l26"
  }

  agent {
    enabled = true
  }

  cpu {
    cores = 2
    type  = "host"
  }

  # Keep floating == dedicated (Proxmox UI default) so the virtio-balloon device
  # reports accurate guest RAM usage without dynamically shrinking memory.
  memory {
    dedicated = 2048
    floating  = 2048
  }

  scsi_hardware = "virtio-scsi-single"

  disk {
    datastore_id = "local-lvm"
    import_from  = proxmox_download_file.debian_13_cloud[each.value.node].id
    interface    = "scsi0"
    iothread     = true
    discard      = "on"
    ssd          = true
    size         = 16
  }

  disk {
    datastore_id = "local-lvm"
    interface    = "scsi1"
    iothread     = true
    discard      = "on"
    ssd          = true
    size         = 250
    file_format  = "raw"
  }

  network_device {
    bridge = "vmbr0"
  }

  serial_device {}

  vga {
    type = "std"
  }

  initialization {
    ip_config {
      ipv4 {
        address = "${each.value.ip}/24"
        gateway = "192.168.0.1"
      }
    }

    dns {
      servers = ["192.168.0.1"]
    }

    user_data_file_id = proxmox_virtual_environment_file.pbs_cloud_init[each.key].id
  }

  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      initialization[0].user_data_file_id,
      disk[0].import_from,
    ]
  }
}
