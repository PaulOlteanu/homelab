{...}: {
  imports = [
    ../services/harmonia.nix
  ];

  networking.hostName = "builder";
  sops.defaultSopsFile = ../secrets/builder.yaml;
}
