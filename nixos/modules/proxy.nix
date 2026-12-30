{lib, ...}: {
  options.homelab.proxy = lib.mkOption {
    type = lib.types.attrsOf (lib.types.submodule {
      options = {
        port = lib.mkOption {
          type = lib.types.port;
          description = "Backend TCP port on this host.";
        };
        scheme = lib.mkOption {
          type = lib.types.enum ["http" "https"];
          default = "http";
          description = "Backend URL scheme.";
        };
        insecure = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Skip TLS certificate verification on HTTPS backends.";
        };
      };
    });
    default = {};
    description = "Traefik reverse-proxy routes exposed by this host on edge (keyed by subdomain).";
  };
}
