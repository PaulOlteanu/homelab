{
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

    journald.settings.Journal = {
      SystemMaxUse = "500M";
    };

    vector = {
      enable = true;
      journaldAccess = true;
      settings = {
        sources.journald = {
          type = "journald";
          current_boot_only = false;
        };

        transforms.normalize = {
          type = "remap";
          inputs = ["journald"];
          file = "${./vector-normalize.vrl}";
        };

        transforms.drop_noise = {
          type = "filter";
          inputs = ["normalize"];
          condition = ''
            !(.service == "cloudflare-warp" && (.level == "debug" || contains(string(._msg) ?? "", "MasqueTunnelStatsUpdated")))
          '';
        };

        sinks.victorialogs = {
          type = "http";
          inputs = ["drop_noise"];
          uri = lib.mkDefault "http://${hosts.vms.o11y.ip}:9428/insert/jsonline?_stream_fields=host,service&_msg_field=_msg&_time_field=_time";
          compression = "gzip";
          encoding.codec = "json";
          framing.method = "newline_delimited";
          healthcheck.enabled = false;
        };
      };
    };
  };
}
