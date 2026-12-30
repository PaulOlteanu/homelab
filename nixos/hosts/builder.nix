{
  config,
  lib,
  ...
}: let
  hosts = builtins.fromJSON (builtins.readFile ../../hosts.json);
  cacheClients = lib.mapAttrsToList (_: v: v.ip) (lib.removeAttrs hosts.vms ["builder"]);
in {
  homelab.proxy.cache.port = 5000;

  networking = {
    hostName = "builder";
    firewall.extraInputRules = ''
      # Allow homelab VMs (including edge/Traefik) to reach Harmonia binary cache
      ip saddr { ${lib.concatStringsSep ", " cacheClients} } tcp dport 5000 accept
    '';
  };

  nix.settings = {
    max-jobs = "auto";
    cores = 0;
    # Automatically GC when free space drops below 5 GiB, freeing up to 15 GiB
    min-free = 5 * 1024 * 1024 * 1024;
    max-free = 15 * 1024 * 1024 * 1024;
  };

  sops = {
    defaultSopsFile = ../secrets/builder.yaml;
    secrets.harmonia_signing_key = {
      restartUnits = ["harmonia.service"];
    };
  };

  services.harmonia.cache = {
    enable = true;
    signKeyPaths = [config.sops.secrets.harmonia_signing_key.path];
    settings = {
      bind = "[::]:5000";
      priority = 30;
    };
  };
}
