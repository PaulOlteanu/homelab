{
  config,
  pkgs,
  lib,
  ...
}: let
  hosts = builtins.fromJSON (builtins.readFile ../../hosts.json);
  edgeCfg = hosts.vms.edge;
  labDomain = "lab.paulolteanu.ca";
  hasSecrets = builtins.pathExists ../secrets/edge.yaml;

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

  routes = lib.foldl' lib.recursiveUpdate {} [
    (mkProxyRoute {
      subdomain = "grafana";
      url = "http://${hosts.vms.o11y.ip or "192.168.0.180"}:3000";
    })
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
in {
  config = lib.mkMerge [
    {
      nixpkgs.config.allowUnfreePredicate = pkg:
        builtins.elem (lib.getName pkg) ["cloudflare-warp" "cloudflare-warp-headless"];

      networking = {
        hostName = "edge";
        useDHCP = false;
        useNetworkd = true;
        nameservers = ["10.0.10.1"];
        resolvconf.extraConfig = "name_servers=10.0.10.1";
        firewall = {
          allowedTCPPorts = [80 443];
          checkReversePath = "loose";
          trustedInterfaces = ["CloudflareWARP"];
        };
        nat = {
          enable = true;
          internalInterfaces = ["CloudflareWARP"];
        };
      };

      boot.kernel.sysctl."net.ipv4.ip_forward" = 1;

      # Disable systemd-resolved so warp-svc uses file-based /etc/resolv.conf
      # cleanly (warp-svc fails to parse NixOS's unhyphenated systemd version).
      services.resolved.enable = false;

      systemd.network = {
        enable = true;
        networks."10-lan" = {
          matchConfig.Type = "ether";
          address = ["${edgeCfg.ip}/24"];
          gateway = ["10.0.10.1"];
          dns = ["10.0.10.1"];
          networkConfig.IPv6AcceptRA = true;
        };
      };
    }

    (lib.mkIf hasSecrets {
    sops = {
      defaultSopsFile = ../secrets/edge.yaml;
      secrets = {
        cf_dns_api_token = {};
        warp_connector_token = {};
      };
      templates."traefik.env" = {
        owner = "traefik";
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

    systemd.services.traefik.after = ["warp-connector-setup.service"];

    systemd.services.warp-connector-setup = {
      description = "Register and connect Cloudflare WARP Connector";
      after = ["cloudflare-warp.service" "network-online.target"];
      wants = ["cloudflare-warp.service" "network-online.target"];
      wantedBy = ["multi-user.target"];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        set -euo pipefail
        WARP="${warpPkg}/bin/warp-cli"

        for _ in $(seq 1 30); do
          if "$WARP" --accept-tos status >/dev/null 2>&1; then
            break
          fi
          sleep 1
        done

        if ! "$WARP" --accept-tos registration show >/dev/null 2>&1; then
          TOKEN="$(cat ${config.sops.secrets.warp_connector_token.path})"
          "$WARP" --accept-tos connector new "$TOKEN"
        fi

        "$WARP" --accept-tos connect
      '';
    };
    })
  ];
}
