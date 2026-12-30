{
  config,
  pkgs,
  lib,
  modulesPath,
  ...
}: let
  sshKeys = builtins.fromJSON (builtins.readFile ../ssh-keys.json);
in {
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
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

  networking.useDHCP = lib.mkDefault true;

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

    prometheus.exporters.node = {
      enable = true;
      port = 9100;
      openFirewall = true;
      enabledCollectors = ["systemd"];
    };

    journald.upload = {
      enable = true;
      settings.Upload = {
        URL = lib.mkDefault "http://o11y.lab.paulolteanu.ca:9428/insert/journald";
      };
    };
  };

  systemd.services.systemd-journal-upload = lib.mkIf config.services.journald.upload.enable {
    unitConfig.StartLimitIntervalSec = 0;
    serviceConfig.Restart = lib.mkForce "always";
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
      auto-optimise-store = true;
    };
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 30d";
    };
  };

  system.stateVersion = "25.11";
}
