{
  config,
  hosts,
  ...
}: {
  homelab.proxy.cache = {
    port = 5000;
    homepage = {
      name = "Nix Binary Cache";
      description = "Harmonia binary cache & remote builder";
      icon = "nixos.svg";
      widget = {
        type = "prometheusmetric";
        url = "http://${hosts.vms.o11y.ip}:8428";
        metrics = [
          {
            label = "CPU";
            query = ''100 - (avg(rate(node_cpu_seconds_total{instance="builder",mode="idle"}[5m])) * 100)'';
            format.type = "percent";
          }
          {
            label = "MEM";
            query = ''(1 - (node_memory_MemAvailable_bytes{instance="builder"} / node_memory_MemTotal_bytes{instance="builder"})) * 100'';
            format.type = "percent";
          }
          {
            label = "Store Free";
            query = ''node_filesystem_avail_bytes{instance="builder",mountpoint="/"}'';
            format.type = "bbytes";
          }
        ];
      };
    };
  };

  networking = {
    hostName = "builder";
    firewall.allowedTCPPorts = [5000];
  };

  nix.settings = {
    max-jobs = "auto";
    cores = 0;
    # Automatically GC when free space drops below 5 GiB, freeing up to 15 GiB
    min-free = 5 * 1024 * 1024 * 1024;
    max-free = 15 * 1024 * 1024 * 1024;
  };

  sops = {
    defaultSopsFile = ../secrets/builder.yaml;
    secrets.harmonia_signing_key = {
      restartUnits = ["harmonia.service"];
    };
  };

  services.harmonia.cache = {
    enable = true;
    signKeyPaths = [config.sops.secrets.harmonia_signing_key.path];
    settings = {
      bind = "[::]:5000";
      priority = 30;
    };
  };
}
