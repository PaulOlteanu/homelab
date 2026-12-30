{
  lib,
  self,
  hosts,
  ...
}: let
  labDomain = hosts.domain;
  vmUrl = "http://${hosts.vms.o11y.ip}:8428";

  proxmoxEntries =
    lib.mapAttrsToList (name: cfg: {
      "Proxmox ${name}" = {
        href = "https://${name}.${labDomain}";
        description = "Proxmox VE node (${cfg.ip})";
        icon = "proxmox.svg";
        ping = cfg.ip;
        widget = {
          type = "prometheusmetric";
          url = vmUrl;
          metrics = [
            {
              label = "VMs";
              query = ''count(system_mem{object="qemu",nodename="${name}"} > 0) or vector(0)'';
              format.type = "number";
            }
            {
              label = "CPU";
              query = ''cpustat_cpu{object="nodes",host="${name}"} * 100'';
              format.type = "percent";
            }
            {
              label = "MEM";
              query = ''memory_memused{object="nodes",host="${name}"} / memory_memtotal{object="nodes",host="${name}"} * 100'';
              format.type = "percent";
            }
            {
              label = "NVMe";
              query = ''max(smartctl_device_temperature{instance="${name}",temperature_type=~"current|"})'';
              format = {
                type = "number";
                suffix = "°C";
              };
            }
          ];
        };
      };
    })
    hosts.proxmox;

  pbsEntries =
    lib.mapAttrsToList (name: cfg: let
      subdomain = lib.replaceStrings ["-"] [""] name;
      displayNum = lib.removePrefix "pbs-" name;
    in {
      "PBS ${displayNum}" = {
        href = "https://${subdomain}.${labDomain}";
        description = "Proxmox Backup Server (${cfg.ip})";
        icon = "proxmox-backup-server.svg";
        ping = cfg.ip;
        widget = {
          type = "prometheusmetric";
          url = vmUrl;
          metrics = [
            {
              label = "Datastore";
              query = ''blockstat_used{host="${name}",datastore="backups"} / blockstat_total{host="${name}",datastore="backups"} * 100'';
              format.type = "percent";
            }
            {
              label = "Free";
              query = ''blockstat_total{host="${name}",datastore="backups"} - blockstat_used{host="${name}",datastore="backups"}'';
              format.type = "bbytes";
            }
            {
              label = "CPU";
              query = ''100 - (avg(rate(node_cpu_seconds_total{instance="${name}",mode="idle"}[5m])) * 100)'';
              format.type = "percent";
            }
            {
              label = "MEM";
              query = ''(1 - (node_memory_MemAvailable_bytes{instance="${name}"} / node_memory_MemTotal_bytes{instance="${name}"})) * 100'';
              format.type = "percent";
            }
          ];
        };
      };
    })
    hosts.pbs;

  discoveredEntries = lib.concatLists (
    lib.mapAttrsToList (
      hostName: hostCfg:
        lib.concatLists (
          lib.mapAttrsToList (
            subdomain: proxyCfg:
              lib.optional (proxyCfg.homepage != null) {
                inherit (proxyCfg.homepage) category name;
                entry = {
                  ${proxyCfg.homepage.name} =
                    {
                      href =
                        if subdomain == "@"
                        then "https://${labDomain}"
                        else "https://${subdomain}.${labDomain}";
                      ping = hosts.vms.${hostName}.ip;
                    }
                    // lib.optionalAttrs (proxyCfg.homepage.description != "") {
                      inherit (proxyCfg.homepage) description;
                    }
                    // lib.optionalAttrs (proxyCfg.homepage.icon != null) {
                      inherit (proxyCfg.homepage) icon;
                    }
                    // lib.optionalAttrs (proxyCfg.homepage.widget != null) {
                      inherit (proxyCfg.homepage) widget;
                    };
                };
              }
          )
          hostCfg.config.homelab.proxy
        )
    )
    self.nixosConfigurations
  );

  groupedServices = lib.mapAttrsToList (
    category: items: {
      ${category} = map (item: item.entry) (
        lib.sort (a: b: a.name < b.name) items
      );
    }
  ) (lib.groupBy (item: item.category) discoveredEntries);
in {
  homelab.proxy."@".port = 8082;

  networking.hostName = "apps";

  services.homepage-dashboard = {
    enable = true;
    listenPort = 8082;
    openFirewall = true;
    allowedHosts = labDomain;

    settings = {
      title = "Homelab";
      theme = "dark";
      color = "slate";
      headerStyle = "clean";
    };

    services =
      [
        {
          "Infrastructure" = proxmoxEntries ++ pbsEntries;
        }
      ]
      ++ groupedServices;
  };
}
