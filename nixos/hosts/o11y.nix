{...}: {
  imports = [
    ../services/victoriametrics.nix
    ../services/victorialogs.nix
    ../services/grafana.nix
  ];

  networking.hostName = "o11y";
}
