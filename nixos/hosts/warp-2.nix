{...}: {
  imports = [
    ../services/warp-connector
  ];

  networking.hostName = "warp-2";
  sops.defaultSopsFile = ../secrets/warp.yaml;
}
