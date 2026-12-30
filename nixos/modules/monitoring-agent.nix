{
  config,
  lib,
  hosts,
  ...
}: {
  services = {
    prometheus.exporters.node = {
      enable = true;
      port = 9100;
      openFirewall = true;
      enabledCollectors = ["systemd"];
    };

    journald = {
      settings.Journal = {
        SystemMaxUse = "500M";
      };
      upload = {
        enable = true;
        settings.Upload = {
          URL = lib.mkDefault "http://${hosts.vms.o11y.ip}:9428/insert/journald";
        };
      };
    };
  };

  systemd.services.systemd-journal-upload = lib.mkIf config.services.journald.upload.enable {
    unitConfig.StartLimitIntervalSec = 0;
    serviceConfig.Restart = lib.mkForce "always";
  };
}
