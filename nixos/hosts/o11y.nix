{...}: {
  imports = [
    ../services/victoriametrics.nix
    ../services/victorialogs.nix
    ../services/grafana
  ];

  networking.hostName = "o11y";
}
