{
  lib,
  hosts,
  ...
}: let
  remoteNodeTargets =
    lib.mapAttrsToList (name: cfg: {
      targets = ["${cfg.ip}:9100"];
      labels = {
        instance = name;
      };
    })
    (hosts.proxmox // hosts.pbs // (lib.removeAttrs (hosts.vms or {}) ["o11y"]));
in {
  networking.firewall.allowedTCPPorts = [
    8428 # VictoriaMetrics HTTP API / ingestion
  ];

  services.victoriametrics = {
    enable = true;
    listenAddress = ":8428";
    retentionPeriod = "90d";
    extraOptions = [
      "-memory.allowedPercent=30"
    ];
    prometheusConfig = {
      global = {
        scrape_interval = "15s";
      };
      scrape_configs = [
        {
          job_name = "victoriametrics";
          static_configs = [{targets = ["127.0.0.1:8428"];}];
        }
        {
          job_name = "victorialogs";
          static_configs = [{targets = ["127.0.0.1:9428"];}];
        }
        {
          job_name = "traefik";
          static_configs = [
            {
              targets = ["${hosts.vms.edge.ip}:8082"];
              labels = {
                instance = "edge";
              };
            }
          ];
        }
        {
          job_name = "smartctl";
          scrape_interval = "60s";
          static_configs =
            lib.mapAttrsToList (name: cfg: {
              targets = ["${cfg.ip}:9633"];
              labels = {
                instance = name;
              };
            })
            hosts.proxmox;
        }
        {
          job_name = "node";
          static_configs =
            [
              {
                targets = ["127.0.0.1:9100"];
                labels = {
                  instance = "o11y";
                };
              }
            ]
            ++ remoteNodeTargets;
        }
      ];
    };
  };
}
