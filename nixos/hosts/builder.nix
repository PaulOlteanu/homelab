{...}: {
  imports = [
    ../services/harmonia.nix
    ../services/github-runner.nix
  ];

  networking.hostName = "builder";
  sops.defaultSopsFile = ../secrets/builder.yaml;
}
