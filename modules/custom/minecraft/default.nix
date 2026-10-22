# modules/custom/minecraft/default.nix
#
# Minecraft servers as OCI containers. Only one is active at a time: they
# conflict with each other and are ordered against each other, so starting one
# stops the other before it can fail to bind the shared host port.
#
# `mc-manage` switches the active server, records the choice, restores it on
# boot, and drives the restic backups of the server data.
#
#   imports = [ lib.my.modules.minecraft ];
#   nixosModules.minecraft.enable = true;
{
  config,
  lib,
  pkgs,
  utils,
  ...
}:
let
  cfg = config.nixosModules.minecraft;

  inherit (utils.systemdUtils.unitOptions) unitOption;

  names = lib.attrNames cfg.servers;

  # Read from the oci-containers module so the unit names cannot disagree.
  backend = config.virtualisation.oci-containers.backend;

  unitOf = name: "${backend}-${name}";

  dataDirOf =
    name: server: if server.dataDir == null then "${cfg.stateDir}/${name}-data" else server.dataDir;

  conflictsOf = name: map (other: "${unitOf other}.service") (lib.filter (n: n != name) names);

  # `Conflicts=` carries no ordering, and the servers share a host port, so the
  # old one has to be fully stopped before the new one starts. Ordering by
  # name keeps the graph acyclic - mutual `After=` would be a cycle.
  afterOf = name: map (other: "${unitOf other}.service") (lib.filter (n: n < name) names);

  # The container CLI, so the backup scripts talk to the same podman the
  # containers were started with.
  backendPackage =
    if backend == "podman" then
      config.virtualisation.podman.package
    else
      config.virtualisation.docker.package;

  backendExe = lib.getExe backendPackage;

  # The restic backup of the server data. The name is shared with the service
  # the module creates, so `mc-manage backup` can start it.
  resticBackupName = "minecraft-local";

  # The sops secret holding the repository password. The secret has to be
  # declared in the same evaluation, which the assertion below checks.
  hasSecret =
    config ? sops
    && builtins.hasAttr "secrets" config.sops
    && builtins.hasAttr cfg.backup.secretName config.sops.secrets;

  secretPath = if hasSecret then config.sops.secrets.${cfg.backup.secretName}.path else null;

  # Only one server runs, so only the running one needs its world flushed
  # before the backup and unlocked after it. The prepare hook records which
  # instance it quiesced, so the cleanup hook un-quiesces that same one even
  # if the active server changed while the backup ran.
  activeServerLookup = lib.concatMapStringsSep "\n" (
    name:
    ''if [ -z "$server" ] && systemctl is-active --quiet "${unitOf name}.service"; then server="${name}"; fi''
  ) names;

  quiesceRecord = "${cfg.stateDir}/backup-quiesced-server";

  # `services.restic.backups.<name>.backupPrepareCommand` takes the body of
  # the script, and restic writes it out verbatim, so it needs its own shebang.
  # The unit's PATH is the restic service's, which has no podman in it, hence
  # the absolute path to the container CLI.
  prepareScript = ''
    #!${pkgs.bash}/bin/bash
    set -euo pipefail

    server=""
    ${activeServerLookup}

    rm -f ${lib.escapeShellArg quiesceRecord}

    if [ -z "$server" ]; then
      echo "No active server; continuing snapshot."
      exit 0
    fi

    echo "$server" >${lib.escapeShellArg quiesceRecord}

    echo "Locking world writes on: $server"
    ${backendExe} exec "$server" rcon-cli "say [Server] Starting local backup..." || true
    ${backendExe} exec "$server" rcon-cli "save-off" || true
    ${backendExe} exec "$server" rcon-cli "save-all flush" || true
    sleep 3
  '';

  cleanupScript = ''
    #!${pkgs.bash}/bin/bash
    set -euo pipefail

    server=""
    if [ -f ${lib.escapeShellArg quiesceRecord} ]; then
      server=$(cat ${lib.escapeShellArg quiesceRecord})
      rm -f ${lib.escapeShellArg quiesceRecord}
    fi

    if [ -z "$server" ]; then
      exit 0
    fi

    echo "Re-enabling world writes on: $server"
    ${backendExe} exec "$server" rcon-cli "save-on" || true
    ${backendExe} exec "$server" rcon-cli "say [Server] Local backup complete!" || true
  '';
in
{
  options.nixosModules.minecraft = {
    enable = lib.mkEnableOption "Minecraft servers running as OCI containers";

    port = lib.mkOption {
      type = lib.types.port;
      default = 25565;
      description = ''
        Port the Minecraft server is published on. All servers share it, since
        only one of them runs at a time.
      '';
    };

    containerPort = lib.mkOption {
      type = lib.types.port;
      default = 25565;
      description = "Port the Minecraft server listens on inside the container.";
    };

    stateDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/minecraft";
      description = ''
        Directory holding the per-server data directories and the file that
        records the active server.
      '';
    };

    activeServerFile = lib.mkOption {
      type = lib.types.str;
      default = "${cfg.stateDir}/active_server";
      description = ''
        File recording the name of the active server. Read on boot to restore
        the previous selection.
      '';
    };

    dataUid = lib.mkOption {
      type = lib.types.int;
      default = 1000;
      description = "UID owning the server data directories.";
    };

    dataGid = lib.mkOption {
      type = lib.types.int;
      default = 1000;
      description = "GID owning the server data directories.";
    };

    backup = {
      enable = lib.mkEnableOption "Restic backups of the Minecraft server data";

      repository = lib.mkOption {
        type = lib.types.str;
        default = "/mnt/backup/minecraft-restic";
        description = "Restic repository holding the server data.";
      };

      secretName = lib.mkOption {
        type = lib.types.str;
        default = "restic-password";
        description = ''
          Name of the sops secret holding the repository password. The secret
          must be declared in the same evaluation.
        '';
      };

      mountPoint = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          Mount point the repository lives on. When set, the backup is skipped
          unless that path is a mount point, so a disk that failed to mount
          cannot be mistaken for an empty repository.
        '';
      };

      initialize = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Create the repository if it does not exist. Only safe together with
          `mountPoint`, which keeps an unmounted disk from being initialized
          as an empty repository on the root filesystem.
        '';
      };

      exclude = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "*.log"
          "*.log.gz"
          "crash-reports"
          "backups"
          "cache"
        ];
        description = "Patterns excluded from the backup.";
      };

      pruneOpts = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "--keep-daily 7"
          "--keep-weekly 4"
          "--keep-monthly 6"
        ];
        description = "Retention options passed to `restic forget --prune`.";
      };

      timerConfig = lib.mkOption {
        type = lib.types.nullOr (lib.types.attrsOf unitOption);
        default = {
          OnCalendar = "*-*-* 03:00:00";
          Persistent = true;
        };
        description = "When the backup runs. Null disables the timer.";
      };
    };

    servers = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          { name, ... }: {
            options = {
              description = lib.mkOption {
                type = lib.types.str;
                default = name;
                description = "Human readable name of the server, shown by `mc-manage status`.";
              };

              image = lib.mkOption {
                type = lib.types.str;
                description = "OCI image to run the server from.";
              };

              environment = lib.mkOption {
                type = lib.types.attrsOf lib.types.str;
                default = { };
                description = "Environment variables passed to the container.";
              };

              dataDir = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = ''
                  Host directory holding the server's persistent data. Defaults
                  to `<stateDir>/<name>-data`.
                '';
              };

              volumes = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
                description = "Extra volumes to attach to the container, in `src:dst` form.";
              };
            };
          }
        )
      );
      default = { };
      description = "Minecraft servers to run. Only one of them is active at a time.";
    };

    package = lib.mkOption {
      type = lib.types.package;
      visible = false;
      default = pkgs.callPackage ./package.nix {
        servers = cfg.servers;
        inherit (cfg) activeServerFile;
        inherit backend;
        dataDirs = lib.mapAttrs (name: server: dataDirOf name server) cfg.servers;
        inherit (cfg) dataUid dataGid;
        backupEnabled = cfg.backup.enable;
        backupRepository = if cfg.backup.enable then cfg.backup.repository else "";
        backupPasswordFile = if cfg.backup.enable && secretPath != null then secretPath else "";
        backupMountPoint = if cfg.backup.enable then (cfg.backup.mountPoint or "") else "";
        backupUnit = "restic-backups-${resticBackupName}.service";
      };
      description = ''
        The `mc-manage` derivation. Pin onto `systemd.path` when the tool must
        be available to a service but not on `$PATH`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = !cfg.backup.enable || hasSecret;
        message = ''
          nixosModules.minecraft.backup is enabled, but the sops secret
          "${cfg.backup.secretName}" is not declared in this evaluation.
        '';
      }
      {
        # Without the mount point the backup disk is unguarded, and restic
        # would initialize an empty repository on the root filesystem.
        assertion = !cfg.backup.enable || !cfg.backup.initialize || cfg.backup.mountPoint != null;
        message = ''
          nixosModules.minecraft.backup.initialize is on without a backup.mountPoint,
          so an unmounted repository disk would be initialized as an empty repository
          on the root filesystem. Set backup.mountPoint, or turn initialize off.
        '';
      }
    ];

    virtualisation.oci-containers.containers = lib.mapAttrs (name: server: {
      inherit (server) image environment;

      serviceName = unitOf name;
      ports = [ "${toString cfg.port}:${toString cfg.containerPort}" ];

      volumes = [
        "${dataDirOf name server}:/data"
      ]
      ++ server.volumes;

      extraOptions = [ "--stop-timeout=120" ];

      # Only the active server runs; the restore unit starts it on boot.
      autoStart = false;
    }) cfg.servers;

    systemd.services =
      (lib.mapAttrs' (
        name: _:
        lib.nameValuePair (unitOf name) {
          conflicts = conflictsOf name;
          after = afterOf name;

          # The servers are long lived; a rebuild must not restart them.
          restartIfChanged = false;

          serviceConfig = {
            TimeoutStopSec = lib.mkForce 130;
          };
        }
      ) cfg.servers)
      // lib.optionalAttrs (names != [ ]) {
        minecraft-active-server = {
          description = "Restore active Minecraft server selection";
          wantedBy = [ "multi-user.target" ];
          after = [ "network.target" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = pkgs.writeShellScript "restore-mc" ''
              STATE_FILE=${lib.escapeShellArg cfg.activeServerFile}
              if [ -f "$STATE_FILE" ]; then
                TARGET=$(cat "$STATE_FILE")
                case "$TARGET" in
                  ${lib.concatMapStringsSep "|" (n: lib.escapeShellArg n) names})
                    systemctl start "${backend}-$TARGET.service"
                    ;;
                esac
              fi
            '';
          };
        };
      }
      // lib.optionalAttrs (cfg.backup.enable && cfg.backup.mountPoint != null) {
        # A missing disk must not be mistaken for an empty repository.
        #
        # The mount is `nofail`, so the disk may still be coming up when the
        # timer fires - and with `Persistent` a run missed while the machine
        # was off fires right after boot. Ordering the unit after the mount
        # means the condition is evaluated against a settled filesystem
        # rather than against a directory that is about to be covered.
        # `Requires` (not just `After`) so a failed mount does not leave the
        # unit queued indefinitely.
        "restic-backups-${resticBackupName}" = {
          after = [ "${utils.escapeSystemdPath cfg.backup.mountPoint}.mount" ];
          requires = [ "${utils.escapeSystemdPath cfg.backup.mountPoint}.mount" ];
          unitConfig.ConditionPathIsMountPoint = cfg.backup.mountPoint;
        };
      };

    systemd.tmpfiles.rules = [
      "d ${cfg.stateDir} 0755 root root - -"
    ]
    ++ lib.mapAttrsToList (
      name: server: "d ${dataDirOf name server} 0755 ${toString cfg.dataUid} ${toString cfg.dataGid} - -"
    ) cfg.servers;

    # Publishing a port bypasses the firewall, so it has to be opened here.
    networking.firewall.allowedTCPPorts = [ cfg.port ];

    services.restic.backups.${resticBackupName} = lib.mkIf cfg.backup.enable {
      inherit (cfg.backup) initialize;

      repository = cfg.backup.repository;
      passwordFile = secretPath;

      # Derived from the declared servers, so a new server is backed up
      # without touching this file.
      paths = map (name: dataDirOf name cfg.servers.${name}) names;

      exclude = cfg.backup.exclude;
      pruneOpts = cfg.backup.pruneOpts;

      backupPrepareCommand = prepareScript;
      backupCleanupCommand = cleanupScript;

      timerConfig = cfg.backup.timerConfig;
    };

    environment.systemPackages = [ cfg.package ];
  };
}
