{
  config,
  lib,
  self,
  hosts,
  ...
}: let
  labDomain = hosts.domain;

  mkProxyRoute = {
    subdomain,
    url,
    insecure ? false,
    rootRedirect ? null,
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
    redirectMiddleware = "${name}-root-redirect";
  in
    {
      routers.${name} =
        {
          rule = "Host(`${host}`)";
          entryPoints = ["websecure"];
          service = name;
        }
        // lib.optionalAttrs (rootRedirect != null) {
          middlewares = [redirectMiddleware];
        };
      services.${name}.loadBalancer =
        {
          servers = [{inherit url;}];
        }
        // lib.optionalAttrs insecure {
          serversTransport = "insecure";
        };
    }
    // lib.optionalAttrs (rootRedirect != null) {
      middlewares.${redirectMiddleware}.redirectRegex = {
        regex = "^(https?://[^/]+)/?$";
        replacement = "\${1}${rootRedirect}";
        permanent = false;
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
              inherit (proxyCfg) insecure rootRedirect;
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

  networking.firewall = {
    allowedTCPPorts = [
      80
      443
      8082 # Traefik Prometheus metrics & internal API
    ];
    allowedUDPPorts = [
      443
    ];
  };

  sops = {
    secrets.cf_dns_api_token = {};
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
      log.format = "json";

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

  # Order Traefik after network-online and WARP setup (without a hard
  # dependency) so ACME DNS-01 doesn't race warp-svc touching DNS, while
  # still allowing local HTTPS access if WARP fails.
  systemd.services.traefik = {
    after = ["network-online.target" "warp-connector-setup.service"];
    wants = ["network-online.target"];
  };
}
