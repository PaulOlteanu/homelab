{hosts, ...}: {
  homelab.proxy.logs = {
    port = 9428;
    rootRedirect = "/select/vmui/";
    homepage = {
      name = "VictoriaLogs";
      description = "Log storage & LogsQL explorer (vmui)";
      icon = "victorialogs.svg";
      widget = {
        type = "prometheusmetric";
        url = "http://${hosts.vms.o11y.ip}:8428";
        metrics = [
          {
            label = "Logs/s";
            query = "sum(rate(vl_rows_ingested_total[5m]))";
            format = {
              type = "number";
              maximumFractionDigits = 1;
            };
          }
          {
            label = "Stored";
            query = "sum(vl_compressed_data_size_bytes)";
            format.type = "bbytes";
          }
          {
            label = "Rows";
            query = "sum(vl_storage_rows)";
            format.type = "number";
          }
        ];
      };
    };
  };

  networking.firewall.allowedTCPPorts = [
    9428 # VictoriaLogs HTTP API / ingestion
  ];

  services.victorialogs = {
    enable = true;
    listenAddress = ":9428";
    extraOptions = [
      "-retentionPeriod=30d"
      "-retention.maxDiskSpaceUsageBytes=20GiB"
      "-memory.allowedPercent=25"
      "-loggerFormat=json"
    ];
  };

  services.vector.settings.sinks.victorialogs.uri =
    "http://127.0.0.1:9428/insert/jsonline?_stream_fields=host,service&_msg_field=_msg&_time_field=_time";

  systemd.services.vector = {
    after = ["victorialogs.service"];
    wants = ["victorialogs.service"];
  };
}
