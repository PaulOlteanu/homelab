{
  pkgs,
  lib,
  ...
}: let
  hosts = builtins.fromJSON (builtins.readFile ../../hosts.json);
  o11yCfg = hosts.vms.o11y;
  remoteNodeTargets =
    lib.mapAttrsToList (name: cfg: {
      targets = ["${cfg.ip}:9100"];
      labels = {
        instance = name;
      };
    })
    (hosts.proxmox // hosts.pbs // (lib.removeAttrs (hosts.vms or {}) ["o11y"]));

  fetchDashboard = {
    id,
    revision,
    hash,
  }:
    pkgs.runCommand "grafana-dashboard-${toString id}.json" {} ''
      substitute ${
        pkgs.fetchurl {
          url = "https://grafana.com/api/dashboards/${toString id}/revisions/${toString revision}/download";
          inherit hash;
        }
      } $out \
        --replace-quiet '${"$"}{DS_PROMETHEUS}' 'victoriametrics' \
        --replace-quiet 'version=~\"victoria-metrics-.*\"' 'job=\"victoriametrics\"' \
        --replace-quiet 'version=~\"victoria-logs-.*\"' 'job=\"victorialogs\"'
    '';

  dashboardsDir = pkgs.linkFarm "grafana-dashboards" [
    {
      name = "victoriametrics-single-node.json";
      path = fetchDashboard {
        id = 10229;
        revision = 65;
        hash = "sha256-l5kyg/uobHQiEWoDnqaCVsd/ofjFEGKkOUQgL5iB15A=";
      };
    }
    {
      name = "victorialogs-single-node.json";
      path = fetchDashboard {
        id = 22084;
        revision = 13;
        hash = "sha256-9gWbPfD9klvxQLt0u1/pJnYaqTV/ZcfugIGq2Cb/KvQ=";
      };
    }
    {
      name = "node-exporter-full.json";
      path = fetchDashboard {
        id = 1860;
        revision = 46;
        hash = "sha256-5Y3cXcU11MkB+U2pZIvD49Wue2946Y4YW86LKJlhzqM=";
      };
    }
    {
      name = "proxmox-ve.json";
      path = ../dashboards/proxmox-ve.json;
    }
  ];
in {
  networking = {
    hostName = "o11y";
    useDHCP = false;
    useNetworkd = true;
    firewall.allowedTCPPorts = [
      3000 # Grafana UI
      8428 # VictoriaMetrics HTTP API / ingestion
      9428 # VictoriaLogs HTTP API / ingestion
    ];
  };

  systemd.network = {
    enable = true;
    networks."10-lan" = {
      matchConfig.Type = "ether";
      address = ["${o11yCfg.ip}/24"];
      gateway = ["10.0.10.1"];
      dns = ["10.0.10.1"];
      networkConfig.IPv6AcceptRA = true;
    };
  };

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

  services.victorialogs = {
    enable = true;
    listenAddress = ":9428";
    extraOptions = [
      "-retentionPeriod=30d"
      "-memory.allowedPercent=25"
    ];
  };

  services.journald.upload.settings.Upload.URL = "http://127.0.0.1:9428/insert/journald";

  systemd.services.systemd-journal-upload = {
    after = ["victorialogs.service"];
    partOf = ["victorialogs.service"];
    wantedBy = ["victorialogs.service"];
    preStart = ''
      for _ in $(seq 1 20); do
        if ${pkgs.curl}/bin/curl -sf http://127.0.0.1:9428/health >/dev/null 2>&1; then
          exit 0
        fi
        sleep 0.25
      done
      exit 1
    '';
  };

  services.grafana = {
    enable = true;
    declarativePlugins = with pkgs.grafanaPlugins; [
      # Grafana 12+ split Prometheus out of core into an external plugin — do not remove
      prometheus
      victoriametrics-metrics-datasource
      victoriametrics-logs-datasource
    ];

    settings = {
      server = {
        http_addr = "0.0.0.0";
        http_port = 3000;
        domain = "grafana.lab.paulolteanu.ca";
        root_url = "https://grafana.lab.paulolteanu.ca";
      };
      security = {
        secret_key = "$__file{/var/lib/grafana/secret_key}";
      };
      "auth.anonymous" = {
        enabled = true;
        org_role = "Admin";
      };
      auth.disable_login_form = true;
      analytics.reporting_enabled = false;
    };

    provision = {
      enable = true;
      datasources.settings = {
        apiVersion = 1;
        datasources = [
          {
            name = "VictoriaMetrics";
            uid = "victoriametrics";
            type = "prometheus";
            access = "proxy";
            url = "http://127.0.0.1:8428";
            isDefault = true;
          }
          {
            name = "VictoriaMetrics (Native)";
            type = "victoriametrics-metrics-datasource";
            access = "proxy";
            url = "http://127.0.0.1:8428";
            isDefault = false;
          }
          {
            name = "VictoriaLogs";
            uid = "victorialogs";
            type = "victoriametrics-logs-datasource";
            access = "proxy";
            url = "http://127.0.0.1:9428";
            isDefault = false;
          }
        ];
      };

      dashboards.settings.providers = [
        {
          name = "Homelab";
          options.path = dashboardsDir;
        }
      ];
    };
  };

  # Generate Grafana secret_key on first boot
  systemd.services.grafana.preStart = lib.mkBefore ''
    if [ ! -f /var/lib/grafana/secret_key ]; then
      ${pkgs.openssl}/bin/openssl rand -base64 32 > /var/lib/grafana/secret_key
      chmod 0400 /var/lib/grafana/secret_key
    fi
  '';
}
