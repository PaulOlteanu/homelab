{config, ...}: {
  homelab.proxy.cache = {
    port = 5000;
    homepage = {
      name = "Nix Binary Cache";
      description = "Harmonia binary cache & remote builder";
      icon = "nixos.svg";
    };
  };

  networking = {
    hostName = "builder";
    firewall.allowedTCPPorts = [5000];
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
