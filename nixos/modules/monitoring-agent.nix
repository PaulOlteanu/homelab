{
  config,
  lib,
  ...
}: let
  hosts = builtins.fromJSON (builtins.readFile ../../hosts.json);
  labDomain = hosts.domain;
in {
  networking.firewall.extraInputRules = lib.mkIf (config.networking.hostName != "o11y") ''
    # Allow o11y (VictoriaMetrics) to scrape node_exporter
    ip saddr ${hosts.vms.o11y.ip} tcp dport 9100 accept
  '';

  services = {
    prometheus.exporters.node = {
      enable = true;
      port = 9100;
      openFirewall = false;
      enabledCollectors = ["systemd"];
    };

    journald = {
      settings.Journal = {
        SystemMaxUse = "500M";
      };
      upload = {
        enable = true;
        settings.Upload = {
          URL = lib.mkDefault "http://o11y.${labDomain}:9428/insert/journald";
        };
      };
    };
  };

  systemd.services.systemd-journal-upload = lib.mkIf config.services.journald.upload.enable {
    unitConfig.StartLimitIntervalSec = 0;
    serviceConfig.Restart = lib.mkForce "always";
  };
}
