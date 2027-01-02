{...}: {
  imports = [
    ../services/traefik.nix
  ];

  networking.hostName = "edge";
  sops.defaultSopsFile = ../secrets/edge.yaml;
}
