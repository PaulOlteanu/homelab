{...}: {
  imports = [
    ../services/warp-connector
  ];

  networking.hostName = "warp-1";
  sops.defaultSopsFile = ../secrets/warp.yaml;
}
