{
  config,
  pkgs,
  ...
}: {
  users.groups.github-runner = {};
  users.users.github-runner = {
    isSystemUser = true;
    group = "github-runner";
    home = "/var/lib/github-runner";
    createHome = true;
  };

  nix.settings.trusted-users = ["github-runner"];

  sops.secrets = {
    github_runner_token = {
      owner = "github-runner";
      group = "github-runner";
      mode = "0400";
    };
    deploy_ssh_key = {
      owner = "github-runner";
      group = "github-runner";
      mode = "0400";
    };
  };

  services.github-runners.homelab = {
    enable = true;
    url = "https://github.com/PaulOlteanu/homelab";
    name = "builder";
    user = "github-runner";
    group = "github-runner";
    tokenFile = config.sops.secrets.github_runner_token.path;
    replace = true;
    extraLabels = ["homelab" "nixos"];
    extraPackages = with pkgs; [
      nix
      git
      openssh
      jq
    ];
    extraEnvironment = {
      DEPLOY_SSH_KEY = config.sops.secrets.deploy_ssh_key.path;
    };
    serviceOverrides = {
      TimeoutStopSec = 300;
    };
  };

  # Don't kill the runner mid-job when builder deploys itself as the final step
  systemd.services.github-runner-homelab.restartIfChanged = false;
}
