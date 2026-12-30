{pkgs, ...}: {
  networking.firewall.allowedTCPPorts = [
    9428 # VictoriaLogs HTTP API / ingestion
  ];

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
    serviceConfig.ExecStartPre = "${pkgs.curl}/bin/curl -sf --retry 20 --retry-delay 1 --retry-all-errors http://127.0.0.1:9428/health";
  };
}
