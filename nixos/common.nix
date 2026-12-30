{
  config,
  pkgs,
  lib,
  modulesPath,
  ...
}: let
  sshKeys = builtins.fromJSON (builtins.readFile ../ssh-keys.json);
  hosts = builtins.fromJSON (builtins.readFile ../hosts.json);
  vmCfg = hosts.vms.${config.networking.hostName} or null;

  # Harmonia binary cache public key (private key SOPS-encrypted in nixos/secrets/builder.yaml)
  cachePubKey = "cache.lab.paulolteanu.ca-1:JdVvnJorFnNixwQER/wT+T2ShB8dWT414AsRY5gXsJ8=";
in {
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    ./modules/monitoring-agent.nix
    ./modules/proxy.nix
  ];

  boot = {
    loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 5;
      };
      efi.canTouchEfiVariables = true;
    };
    kernelParams = [
      "console=tty0"
      "console=ttyS0,115200n8"
    ];
    tmp.cleanOnBoot = true;
  };

  networking = {
    nftables.enable = true;
    useDHCP = lib.mkDefault (vmCfg == null);
    useNetworkd = lib.mkIf (vmCfg != null) (lib.mkDefault true);
    nameservers = lib.mkIf (vmCfg != null) (lib.mkDefault [vmCfg.gateway]);
  };

  systemd.network = lib.mkIf (vmCfg != null) {
    enable = lib.mkDefault true;
    networks."10-lan" = {
      matchConfig.Type = "ether";
      address = ["${vmCfg.ip}/24"];
      gateway = [vmCfg.gateway];
      dns = lib.mkIf config.services.resolved.enable [vmCfg.gateway];
      networkConfig.IPv6AcceptRA = true;
    };
  };

  zramSwap.enable = true;

  services = {
    qemuGuest.enable = true;
    fstrim.enable = true;

    openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "prohibit-password";
      };
    };
  };

  users.users.root.openssh.authorizedKeys.keys = sshKeys;
  users.users.admin = {
    isNormalUser = true;
    extraGroups = ["wheel"];
    openssh.authorizedKeys.keys = sshKeys;
  };
  security.sudo.wheelNeedsPassword = false;

  sops.age.sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];

  environment.systemPackages = with pkgs; [
    vim
    helix
    htop
    curl
  ];

  nix = {
    settings = {
      experimental-features = ["nix-command" "flakes"];
      trusted-users = ["root" "@wheel"];
      extra-substituters = lib.optionals (config.networking.hostName != "builder") [
        "http://${hosts.vms.builder.ip}:5000"
      ];
      extra-trusted-public-keys = [cachePubKey];
    };
    optimise.automatic = true;
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 30d";
    };
  };

  system.stateVersion = "25.11";
}
