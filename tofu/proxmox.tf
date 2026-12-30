locals {
  debian_13_version = "20261217-2695"
  debian_13_sha512  = "95353a3ba8480eb3560ccbb6cff82738d9d0fb066cc30fff9ce8d6978468f8cb82d5b935b8f150d3f481f33dba62be6b2236e7a79111e33569762269867a2e42"
}

resource "proxmox_download_file" "debian_13_cloud" {
  for_each = toset(local.nodes)

  node_name          = each.key
  datastore_id       = "local"
  content_type       = "import"
  file_name          = "debian-13-genericcloud-amd64-${local.debian_13_version}.qcow2"
  url                = "https://cloud.debian.org/images/cloud/trixie/${local.debian_13_version}/debian-13-genericcloud-amd64-${local.debian_13_version}.qcow2"
  checksum           = local.debian_13_sha512
  checksum_algorithm = "sha512"
  overwrite          = false
}

resource "proxmox_metrics_server" "victoriametrics" {
  name                = "victoriametrics"
  server              = local.hosts.vms["o11y"].ip
  port                = 8428
  type                = "influxdb"
  influx_db_proto     = "http"
  influx_organization = "homelab"
  influx_bucket       = "proxmox"
  influx_token        = "unused"
}
