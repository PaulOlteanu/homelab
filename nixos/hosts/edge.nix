{...}: {
  imports = [
    ../services/traefik.nix
    ../services/warp-connector.nix
  ];

  networking.hostName = "edge";
  sops.defaultSopsFile = ../secrets/edge.yaml;
}
