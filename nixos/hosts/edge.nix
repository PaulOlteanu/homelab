{...}: {
  imports = [
    ../services/traefik.nix
    ../services/warp-connector
  ];

  networking.hostName = "edge";
  sops.defaultSopsFile = ../secrets/edge.yaml;
}
