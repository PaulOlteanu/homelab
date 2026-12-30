{
  config,
  pkgs,
  lib,
  self,
  ...
}: let
  hosts = builtins.fromJSON (builtins.readFile ../../hosts.json);
  labDomain = hosts.domain;

  # Pinned manually because nixpkgs' cloudflare-warp is way behind
  warpPkg = (pkgs.cloudflare-warp.override {headless = true;}).overrideAttrs rec {
    version = "2026.9.3927.0";
    src = pkgs.fetchurl {
      name = "cloudflare-warp_${version}_amd64.deb";
      url = "https://downloads.cloudflareclient.com/v1/download/noble-intel/version/${version}";
      hash = "sha256-G9Hb0wtbWboX3VEjQO5KJJ1Oo3BJHvsbIl2rQ7Ew/2M=";
    };
  };

  mkProxyRoute = {
    subdomain,
    url,
    insecure ? false,
  }: {
    routers.${subdomain} = {
      rule = "Host(`${subdomain}.${labDomain}`)";
      entryPoints = ["websecure"];
      service = subdomain;
    };
    services.${subdomain}.loadBalancer =
      {
        servers = [{inherit url;}];
      }
      // lib.optionalAttrs insecure {
        serversTransport = "insecure";
      };
  };

  nixosRoutes = lib.concatLists (
    lib.mapAttrsToList (
      hostName: hostCfg:
        lib.mapAttrsToList (
          subdomain: proxyCfg:
            mkProxyRoute {
              inherit subdomain;
              url = "${proxyCfg.scheme}://${hosts.vms.${hostName}.ip}:${toString proxyCfg.port}";
              inherit (proxyCfg) insecure;
            }
        )
        hostCfg.config.homelab.proxy
    )
    (lib.removeAttrs self.nixosConfigurations ["edge"])
  );

  externalRoutes = [
    (mkProxyRoute {
      subdomain = "titan1";
      url = "https://${hosts.proxmox.titan1.ip}:8006";
      insecure = true;
    })
    (mkProxyRoute {
      subdomain = "titan2";
      url = "https://${hosts.proxmox.titan2.ip}:8006";
      insecure = true;
    })
    (mkProxyRoute {
      subdomain = "pbs1";
      url = "https://${hosts.pbs."pbs-1".ip}:8007";
      insecure = true;
    })
    (mkProxyRoute {
      subdomain = "pbs2";
      url = "https://${hosts.pbs."pbs-2".ip}:8007";
      insecure = true;
    })
  ];

  routes = lib.foldl' lib.recursiveUpdate {} (nixosRoutes ++ externalRoutes);
in {
  nixpkgs.config.allowUnfreePredicate = pkg:
    builtins.elem (lib.getName pkg) ["cloudflare-warp" "cloudflare-warp-headless"];

  networking = {
    hostName = "edge";
    firewall = {
      allowedTCPPorts = [80 443];
      checkReversePath = "loose";
      trustedInterfaces = ["CloudflareWARP"];
      extraInputRules = ''
        # Allow o11y (VictoriaMetrics) to scrape Traefik Prometheus metrics
        ip saddr ${hosts.vms.o11y.ip} tcp dport 8082 accept
      '';
    };
    nftables.tables.mss-clamp = {
      family = "inet";
      content = ''
        chain forward {
          type filter hook forward priority mangle; policy accept;
          # Clamp TCP MSS to PMTU on forwarded traffic to prevent WARP MTU blackholes
          tcp flags syn / syn,rst tcp option maxseg size set rt mtu
        }
      '';
    };
    nat = {
      enable = true;
      enableIPv6 = true;
      externalInterface = "en+";
      internalInterfaces = ["CloudflareWARP"];
    };
  };

  # Keep accepting IPv6 Router Advertisements when IPv6 forwarding is enabled
  # (networking.nat.enableIPv6 sets net.ipv6.conf.all.forwarding = 1).
  boot.kernel.sysctl = {
    "net.ipv6.conf.all.accept_ra" = 2;
    "net.ipv6.conf.default.accept_ra" = 2;
  };

  # Disable systemd-resolved so warp-svc uses file-based /etc/resolv.conf
  # cleanly (warp-svc fails to parse NixOS's unhyphenated systemd version).
  services.resolved.enable = false;

  sops = {
    defaultSopsFile = ../secrets/edge.yaml;
    secrets = {
      cf_dns_api_token = {};
      warp_connector_token = {};
    };
    templates."traefik.env" = {
      owner = "traefik";
      restartUnits = ["traefik.service"];
      content = ''
        CF_DNS_API_TOKEN=${config.sops.placeholder.cf_dns_api_token}
      '';
    };
  };

  services.traefik = {
    enable = true;
    environmentFiles = [config.sops.templates."traefik.env".path];

    staticConfigOptions = {
      entryPoints = {
        web = {
          address = ":80";
          http.redirections.entryPoint = {
            to = "websecure";
            scheme = "https";
          };
        };
        websecure = {
          address = ":443";
          http.tls = {
            certResolver = "letsencrypt";
            domains = [
              {
                main = labDomain;
                sans = ["*.${labDomain}"];
              }
            ];
          };
        };
        metrics = {
          address = ":8082";
        };
      };

      metrics.prometheus = {
        entryPoint = "metrics";
        addEntryPointsLabels = true;
        addRoutersLabels = true;
        addServicesLabels = true;
      };

      certificatesResolvers.letsencrypt.acme = {
        email = "admin@paulolteanu.ca";
        storage = "/var/lib/traefik/acme.json";
        dnsChallenge = {
          provider = "cloudflare";
          resolvers = ["1.1.1.1:53" "1.0.0.1:53"];
        };
      };
    };

    dynamicConfigOptions.http =
      routes
      // {
        serversTransports.insecure.insecureSkipVerify = true;
      };
  };

  services.cloudflare-warp = {
    enable = true;
    package = warpPkg;
  };

  # Order Traefik after network-online and WARP setup (without a hard
  # dependency) so ACME DNS-01 doesn't race warp-svc touching DNS, while
  # still allowing local HTTPS access if WARP fails.
  systemd.services.traefik = {
    after = ["network-online.target" "warp-connector-setup.service"];
    wants = ["network-online.target"];
  };

  systemd.services.warp-connector-setup = {
    description = "Register and connect Cloudflare WARP Connector";
    after = ["cloudflare-warp.service" "network-online.target"];
    wants = ["network-online.target"];
    bindsTo = ["cloudflare-warp.service"];
    partOf = ["cloudflare-warp.service"];
    wantedBy = ["multi-user.target" "cloudflare-warp.service"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      Restart = "on-failure";
      RestartSec = 5;
    };
    script = ''
      set -euo pipefail
      WARP="${warpPkg}/bin/warp-cli"

      ready=0
      for _ in $(seq 1 30); do
        if "$WARP" --accept-tos status >/dev/null 2>&1; then
          ready=1
          break
        fi
        sleep 1
      done

      if [ "$ready" -ne 1 ]; then
        echo "Timed out waiting for warp-svc to become ready" >&2
        exit 1
      fi

      if ! "$WARP" --accept-tos registration show >/dev/null 2>&1; then
        TOKEN="$(cat ${config.sops.secrets.warp_connector_token.path})"
        "$WARP" --accept-tos connector new "$TOKEN"
      fi

      "$WARP" --accept-tos connect
    '';
  };
}
