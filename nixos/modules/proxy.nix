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
        rootRedirect = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Optional path to redirect requests for / to (e.g. /select/vmui/).";
        };
        homepage = lib.mkOption {
          default = null;
          description = "Optional Homepage dashboard entry for this proxied service.";
          type = lib.types.nullOr (lib.types.submodule {
            options = {
              name = lib.mkOption {
                type = lib.types.str;
                description = "Display name on Homepage.";
              };
              description = lib.mkOption {
                type = lib.types.str;
                default = "";
                description = "Short service description.";
              };
              icon = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = "Homepage icon filename (e.g. grafana.svg).";
              };
              category = lib.mkOption {
                type = lib.types.str;
                default = "Services";
                description = "Homepage service group.";
              };
              widget = lib.mkOption {
                type = lib.types.nullOr (lib.types.attrsOf lib.types.anything);
                default = null;
                description = "Optional Homepage service widget configuration.";
              };
            };
          });
        };
      };
    });
    default = {};
    description = "Traefik reverse-proxy routes exposed by this host on edge (keyed by subdomain).";
  };
}
