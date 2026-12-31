{
  description = "Homelab infrastructure and NixOS VM configurations";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    deploy-rs = {
      url = "github:serokell/deploy-rs";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    self,
    nixpkgs,
    disko,
    deploy-rs,
    sops-nix,
    ...
  }: let
    targetSystem = "x86_64-linux";
    supportedSystems = [
      "aarch64-darwin"
      "x86_64-darwin"
      "x86_64-linux"
      "aarch64-linux"
    ];
    forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
    hosts = builtins.fromJSON (builtins.readFile ./hosts.json);
    sshKeys = builtins.fromJSON (builtins.readFile ./ssh-keys.json);
    vmNames = builtins.attrNames hosts.vms;

    targetPkgs = import nixpkgs {
      system = targetSystem;
    };

    deployPkgs = import nixpkgs {
      system = targetSystem;
      overlays = [
        deploy-rs.overlays.default
        (final: prev: {
          deploy-rs = {
            inherit (targetPkgs) deploy-rs;
            lib = prev.deploy-rs.lib;
          };
        })
      ];
    };

    mkHost = name:
      nixpkgs.lib.nixosSystem {
        system = targetSystem;
        specialArgs = {inherit self hosts sshKeys;};
        modules = [
          disko.nixosModules.disko
          sops-nix.nixosModules.sops
          ./nixos/disko.nix
          ./nixos/common.nix
          ./nixos/hosts/${name}.nix
        ];
      };

    mkBws = pkgs: let
      version = "2.1.0";
      sources = {
        "aarch64-darwin" = {
          target = "aarch64-apple-darwin";
          hash = "sha256-nLHBxuYWTYOy4zmIO6ArTLs3GIzppISxzoJJRDFj4GY=";
        };
        "x86_64-darwin" = {
          target = "x86_64-apple-darwin";
          hash = "sha256-b2JrOXE2iQKvG5hHwCeRobRmaWnXVh4gR2gc3teZdTc=";
        };
        "x86_64-linux" = {
          target = "x86_64-unknown-linux-gnu";
          hash = "sha256-uoIzw6Su5dQ+PHO70E2Z6bxauhO7v9BtibBzq+cyuGA=";
        };
        "aarch64-linux" = {
          target = "aarch64-unknown-linux-gnu";
          hash = "sha256-GCU3VyhuEZ1FATOofrRjv4wc5BjOJMg09PJQ1gy6b54=";
        };
      };
      srcInfo = sources.${pkgs.stdenv.hostPlatform.system};
    in
      pkgs.stdenv.mkDerivation {
        pname = "bws";
        inherit version;
        src = pkgs.fetchurl {
          url = "https://github.com/bitwarden/sdk-sm/releases/download/bws-v${version}/bws-${srcInfo.target}-${version}.zip";
          inherit (srcInfo) hash;
        };
        sourceRoot = ".";
        nativeBuildInputs =
          [pkgs.unzip]
          ++ pkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [pkgs.autoPatchelfHook];
        installPhase = ''
          runHook preInstall
          install -Dm755 bws "$out/bin/bws"
          runHook postInstall
        '';
      };

    mkDeploy = name: {
      hostname = hosts.vms.${name}.ip;
      sshOpts = [
        "-o"
        "UserKnownHostsFile=${./ssh_known_hosts}"
        "-o"
        "UpdateHostKeys=no"
      ];
      remoteBuild = false;
      magicRollback = true;
      profiles.system = {
        user = "root";
        sshUser = "admin";
        path = deployPkgs.deploy-rs.lib.activate.nixos self.nixosConfigurations.${name};
      };
    };
  in {
    nixosConfigurations = nixpkgs.lib.genAttrs vmNames mkHost;
    deploy.nodes = nixpkgs.lib.genAttrs vmNames mkDeploy;

    checks = forAllSystems (
      system: let
        pkgs = import nixpkgs {inherit system;};
        evalCheck =
          pkgs.runCommand "nixos-eval-check" {
            hosts = builtins.concatStringsSep "\n" (
              map (
                name:
                  builtins.unsafeDiscardStringContext
                  self.deploy.nodes.${name}.profiles.system.path.drvPath
              )
              vmNames
            );
          } ''
            echo "$hosts" > $out
          '';

        shellcheck =
          pkgs.runCommand "shellcheck" {
            nativeBuildInputs = [pkgs.shellcheck];
          } ''
            shellcheck \
              ${./ansible/inventory.sh} \
              ${./scripts}/* \
              ${./nixos/services/warp-connector/warp-connector-setup.sh}
            touch $out
          '';
      in
        {
          nixos-eval = evalCheck;
          inherit shellcheck;
        }
        // nixpkgs.lib.optionalAttrs (system == targetSystem) (
          deploy-rs.lib.${targetSystem}.deployChecks self.deploy
        )
    );

    apps = forAllSystems (system: let
      pkgs = import nixpkgs {inherit system;};
    in {
      deploy-rs = {
        type = "app";
        program = "${pkgs.deploy-rs}/bin/deploy";
      };
      nixos-anywhere = {
        type = "app";
        program = "${pkgs.nixos-anywhere}/bin/nixos-anywhere";
      };
    });

    devShells = forAllSystems (system: let
      pkgs = import nixpkgs {inherit system;};
    in {
      default = pkgs.mkShell {
        packages = with pkgs; [
          (mkBws pkgs)
          opentofu
          ansible
          just
          jq
          yq-go
          jujutsu
          alejandra
          shellcheck
          shfmt
          sops
          age
          ssh-to-age
          pkgs.deploy-rs
          nixos-anywhere
        ];
      };
    });
  };
}
