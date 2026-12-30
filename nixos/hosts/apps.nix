{...}: {
  imports = [
    ../services/homepage.nix
  ];

  networking.hostName = "apps";
}
