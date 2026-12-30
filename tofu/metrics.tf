resource "proxmox_metrics_server" "victoriametrics" {
  name                = "victoriametrics"
  server              = "o11y.${local.lab_domain}"
  port                = 8428
  type                = "influxdb"
  influx_db_proto     = "http"
  influx_organization = "homelab"
  influx_bucket       = "proxmox"
  influx_token        = "unused"
}
