{
  lib,
  self,
  hosts,
  ...
}: let
  labDomain = hosts.domain;

  proxmoxEntries =
    lib.mapAttrsToList (name: cfg: {
      "Proxmox ${name}" = {
        href = "https://${name}.${labDomain}";
        description = "Proxmox VE node (${cfg.ip})";
        icon = "proxmox.svg";
        ping = cfg.ip;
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
