{
  config,
  pkgs,
  lib,
  self,
  hosts,
  ...
}: let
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

  warpConnectorSetup = pkgs.writeShellApplication {
    name = "warp-connector-setup";
    runtimeInputs = [warpPkg pkgs.coreutils];
    text = builtins.readFile ../scripts/warp-connector-setup.sh;
  };

  mkProxyRoute = {
    subdomain,
    url,
    insecure ? false,
  }: let
    isApex = subdomain == "@";
    name =
      if isApex
      then "apex"
      else subdomain;
    host =
      if isApex
      then labDomain
      else "${subdomain}.${labDomain}";
  in {
    routers.${name} = {
      rule = "Host(`${host}`)";
      entryPoints = ["websecure"];
      service = name;
    };
    services.${name}.loadBalancer =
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

  externalRoutes =
    (lib.mapAttrsToList (
        name: cfg:
          mkProxyRoute {
            subdomain = name;
            url = "https://${cfg.ip}:8006";
            insecure = true;
          }
      )
      hosts.proxmox)
    ++ (lib.mapAttrsToList (
        name: cfg:
          mkProxyRoute {
            subdomain = lib.replaceStrings ["-"] [""] name;
            url = "https://${cfg.ip}:8007";
            insecure = true;
          }
      )
      hosts.pbs);

  routes = lib.foldl' lib.recursiveUpdate {} (nixosRoutes ++ externalRoutes);
in {
  nixpkgs.config.allowUnfreePredicate = pkg:
    builtins.elem (lib.getName pkg) ["cloudflare-warp" "cloudflare-warp-headless"];

  homelab.proxy.traefik = {
    port = 8082;
    homepage = {
      name = "Traefik";
      description = "Edge reverse proxy & TLS termination";
      icon = "traefik.svg";
      widget = {
        type = "traefik";
        url = "http://${hosts.vms.edge.ip}:8082";
      };
    };
  };

  networking = {
    hostName = "edge";
    firewall = {
      allowedTCPPorts = [
        80
        443
        8082 # Traefik Prometheus metrics
      ];
      allowedUDPPorts = [
        443 # HTTP/3 (QUIC)
      ];
      checkReversePath = "loose";
      trustedInterfaces = ["CloudflareWARP"];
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
          http3 = {};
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

      api.dashboard = true;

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

    dynamicConfigOptions.http = lib.recursiveUpdate routes {
      routers = {
        traefik = {
          rule = "Host(`traefik.${labDomain}`)";
          entryPoints = ["websecure"];
          service = "api@internal";
        };
        traefik-api-internal = {
          rule = "PathPrefix(`/api`)";
          entryPoints = ["metrics"];
          service = "api@internal";
        };
      };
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
