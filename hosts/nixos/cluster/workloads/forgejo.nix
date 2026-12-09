# Forgejo workload with dedicated local PostgreSQL and weekly hard git GC.
{
  config,
  pkgs,
  ...
}:
{
  networking.firewall.allowedTCPPorts = [
    3000
    2222
  ];

  services.forgejo = {
    enable = true;
    package = pkgs.forgejo;

    user = "git";
    group = "git";

    lfs.enable = true;

    database = {
      type = "postgres";
      createDatabase = true;
      user = "git";
      name = "git";
      socket = "/run/postgresql";
    };

    settings = {
      service.DISABLE_REGISTRATION = true;

      server = {
        HTTP_ADDR = "0.0.0.0";
        HTTP_PORT = 3000;
        DOMAIN = "git.amarek.pl";
        ROOT_URL = "https://git.amarek.pl/";

        START_SSH_SERVER = true;
        SSH_LISTEN_HOST = "0.0.0.0";
        SSH_LISTEN_PORT = 2222;
        SSH_PORT = 22;
        SSH_DOMAIN = "amarek.pl";
      };

      repository.ENABLE_PUSH_CREATE_USER = true;

      "repository.signing" = {
        FORMAT = "ssh";
        SIGNING_KEY = "/var/lib/forgejo/ssh-signing-key.pub";
        SIGNING_NAME = "Forgejo";
        SIGNING_EMAIL = "noreply@amarek.pl";

        INITIAL_COMMIT = "always";
        WIKI = "always";
        CRUD_ACTIONS = "always";
        MERGES = "always";
      };
    };
  };

  users.users.git = {
    home = config.services.forgejo.stateDir;
    useDefaultShell = true;
    group = "git";
    isSystemUser = true;
  };
  users.groups.git = { };

  systemd.services.forgejo-hard-gc = {
    description = "Hard Garbage Collection for Forgejo Repositories";
    serviceConfig = {
      Type = "oneshot";
      User = config.services.forgejo.user;
      Group = config.services.forgejo.group;
      Nice = 19;
      CPUSchedulingPolicy = "idle";
      IOSchedulingClass = "idle";
    };

    path = [
      pkgs.git
      pkgs.findutils
      pkgs.coreutils
    ];

    script = ''
      set -euo pipefail

      REPOS_DIR="${config.services.forgejo.stateDir}"
      if [ ! -d "$REPOS_DIR" ]; then
        echo "Repository directory $REPOS_DIR not found!"
        exit 1
      fi

      echo "Starting deep Git GC across repositories in $REPOS_DIR..."

      find "$REPOS_DIR" -type d -name "*.git" | while read -r repo; do
        echo "=== Compacting $repo ==="
        pushd "$repo" > /dev/null
        git reflog expire --all --expire=14.days.ago || true
        git repack -a -d --cruft --cruft-expiration=14.days.ago || true
        git prune --expire=14.days.ago || true
        popd > /dev/null
      done

      echo "Hard GC complete."
    '';
  };

  systemd.timers.forgejo-hard-gc = {
    description = "Weekly Deep Git GC for Forgejo";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "Sun *-*-* 03:30:00";
      Persistent = true;
      RandomizedDelaySec = "1800";
    };
  };
}
