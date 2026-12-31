{
  config,
  pkgs,
  lib,
  ...
}: let
  # Pinned manually because nixpkgs' cloudflare-warp is way behind
  warpPkg = (pkgs.cloudflare-warp.override {headless = true;}).overrideAttrs rec {
    version = "2026.9.3927.0";
    src = pkgs.fetchurl {
      name = "cloudflare-warp_${version}_amd64.deb";
      url = "https://downloads.cloudflareclient.com/v1/download/noble-intel/version/${version}";
      hash = "sha256-G9Hb0wtbWboX3VEjQO5KJJ1Oo3BJHvsbIl2rQ7Ew/2M=";
    };
  };

  warpConnectorSetup = pkgs.writeShellApplication {
    name = "warp-connector-setup";
    runtimeInputs = [warpPkg pkgs.coreutils];
    text = builtins.readFile ./warp-connector-setup.sh;
  };
in {
  nixpkgs.config.allowUnfreePredicate = pkg:
    builtins.elem (lib.getName pkg) ["cloudflare-warp" "cloudflare-warp-headless"];

  networking = {
    firewall = {
      checkReversePath = "loose";
      trustedInterfaces = ["CloudflareWARP"];
    };
    nftables.tables = {
      mss-clamp = {
        family = "inet";
        content = ''
          chain forward {
            type filter hook forward priority mangle; policy accept;
            # Clamp TCP MSS to PMTU on forwarded traffic to prevent WARP MTU blackholes
            tcp flags syn / syn,rst tcp option maxseg size set rt mtu
          }
        '';
      };
      # Masquerade WARP traffic onto VLAN 10 without hardcoding the NIC name
      # (networking.nat.externalInterface doesn't support iptables-style "en+" under nftables).
      warp-nat = {
        family = "inet";
        content = ''
          chain postrouting {
            type nat hook postrouting priority srcnat; policy accept;
            iifname "CloudflareWARP" oifname != "CloudflareWARP" masquerade
          }
        '';
      };
    };
  };

  # Enable IPv4/IPv6 forwarding for WARP Connector and keep accepting IPv6 RAs
  boot.kernel.sysctl = {
    "net.ipv4.conf.all.forwarding" = 1;
    "net.ipv6.conf.all.forwarding" = 1;
    "net.ipv6.conf.all.accept_ra" = 2;
    "net.ipv6.conf.default.accept_ra" = 2;
  };

  # Disable systemd-resolved so warp-svc uses file-based /etc/resolv.conf
  # cleanly (warp-svc fails to parse NixOS's unhyphenated systemd version).
  services.resolved.enable = false;

  sops.secrets.warp_connector_token = {};

  services.cloudflare-warp = {
    enable = true;
    package = warpPkg;
  };

  systemd.services.cloudflare-warp.environment.NO_COLOR = "1";

  systemd.services.warp-connector-setup = {
    description = "Register and connect Cloudflare WARP Connector";
    after = ["cloudflare-warp.service" "network-online.target"];
    wants = ["network-online.target"];
    bindsTo = ["cloudflare-warp.service"];
    partOf = ["cloudflare-warp.service"];
    wantedBy = ["multi-user.target" "cloudflare-warp.service"];
    environment.WARP_TOKEN_FILE = config.sops.secrets.warp_connector_token.path;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      Restart = "on-failure";
      RestartSec = 5;
      ExecStart = lib.getExe warpConnectorSetup;
    };
  };
}
