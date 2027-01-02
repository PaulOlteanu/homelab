# Apex DNS record pointing lab.paulolteanu.ca to Traefik on edge (DNS-only)
resource "cloudflare_dns_record" "lab_apex" {
  zone_id = var.cloudflare_zone_id
  name    = local.lab_domain
  type    = "A"
  content = local.hosts.vms["edge"].ip
  ttl     = 1
  proxied = false
  comment = "Apex record for Traefik reverse proxy on edge VM"
}

# Wildcard DNS record pointing *.lab.paulolteanu.ca to Traefik on edge (DNS-only)
resource "cloudflare_dns_record" "lab_wildcard" {
  zone_id = var.cloudflare_zone_id
  name    = "*.${local.lab_domain}"
  type    = "A"
  content = local.hosts.vms["edge"].ip
  ttl     = 1
  proxied = false
  comment = "Wildcard record for Traefik reverse proxy on edge VM"
}

# Per-VM DNS A records generated from hosts.json (for direct SSH / host access)
resource "cloudflare_dns_record" "vms" {
  for_each = local.hosts.vms

  zone_id = var.cloudflare_zone_id
  name    = "${each.key}.${local.lab_domain}"
  type    = "A"
  content = each.value.ip
  ttl     = 1
  proxied = false
  comment = "Homelab VM ${each.key} (VLAN ${each.value.vlan})"
}

# Cloudflare Mesh (WARP Connector) for private L3 access to VLAN 10 (legacy single-node on edge)
resource "cloudflare_zero_trust_tunnel_warp_connector" "edge" {
  account_id = var.cloudflare_account_id
  name       = "homelab-edge"
}

data "cloudflare_zero_trust_tunnel_warp_connector_token" "edge" {
  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_warp_connector.edge.id
}

# HA Cloudflare Mesh (WARP Connector) for warp-1 and warp-2
resource "cloudflare_zero_trust_tunnel_warp_connector" "mesh" {
  account_id = var.cloudflare_account_id
  name       = "homelab-mesh"
  ha         = true
}

data "cloudflare_zero_trust_tunnel_warp_connector_token" "mesh" {
  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_warp_connector.mesh.id
}

locals {
  lan_warp_hosts = merge(
    { for name, host in local.hosts.proxmox : name => host.ip },
    { for name, host in local.hosts.pbs : name => host.ip },
  )
}

# Advertise VLAN 10 (10.0.10.0/24) over the WARP Connector
resource "cloudflare_zero_trust_tunnel_cloudflared_route" "vlan10" {
  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_warp_connector.edge.id
  network    = "10.0.10.0/24"
  comment    = "Homelab VLAN 10"
}

# Advertise /32 host routes for Proxmox & PBS on LAN (avoids clashing with remote 192.168.0.0/24 networks)
resource "cloudflare_zero_trust_tunnel_cloudflared_route" "lan_hosts" {
  for_each = local.lan_warp_hosts

  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_warp_connector.edge.id
  network    = "${each.value}/32"
  comment    = "Homelab ${each.key}"
}

# WARP Split Tunnel (Include mode): route VLAN 10 and Proxmox/PBS /32s through WARP
resource "cloudflare_zero_trust_device_default_profile" "homelab" {
  account_id = var.cloudflare_account_id

  allow_mode_switch = true
  allow_updates     = true
  allowed_to_leave  = true
  auto_connect      = 0
  captive_portal    = 180
  tunnel_protocol   = "masque"

  include = concat(
    [
      {
        address     = "10.0.10.0/24"
        description = "Homelab VLAN 10"
      }
    ],
    [
      for name, ip in local.lan_warp_hosts : {
        address     = "${ip}/32"
        description = "Homelab ${name}"
      }
    ]
  )
}
