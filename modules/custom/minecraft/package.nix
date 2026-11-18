# modules/custom/minecraft/package.nix
#
# `mc-manage` — switches between, reports on, and backs up the servers declared
# in `nixosModules.minecraft.servers`; the list is interpolated at build time.
{
  lib,
  servers,
  backend,
  activeServerFile,
  dataDirs,
  dataUid,
  dataGid,
  backupEnabled,
  backupRepository,
  backupPasswordFile,
  backupMountPoint,
  backupUnit,
  writeShellApplication,
  systemd,
  coreutils,
  restic,
  jq,
  fzf,
  gawk,
  ...
}:
let
  names = lib.attrNames servers;

  descriptionArray = lib.concatMapStringsSep "\n" (
    name: "  [${lib.escapeShellArg name}]=${lib.escapeShellArg servers.${name}.description}"
  ) names;

  unitArray = lib.concatMapStringsSep "\n" (
    name: "  [${lib.escapeShellArg name}]=${lib.escapeShellArg "${backend}-${name}"}"
  ) names;

  dataDirArray = lib.concatMapStringsSep "\n" (
    name: "  [${lib.escapeShellArg name}]=${lib.escapeShellArg dataDirs.${name}}"
  ) names;

  # Assoc arrays have no iteration order; this keeps the listing stable.
  nameArray = lib.concatMapStringsSep "\n" (name: "  ${lib.escapeShellArg name}") names;

  # Data directory -> server name, so the picker shows servers not bare paths.
  dataDirMap = builtins.toJSON (
    lib.mapAttrs' (name: dir: {
      name = dir;
      value = name;
    }) dataDirs
  );
in
writeShellApplication {
  name = "mc-manage";
  runtimeInputs = [
    systemd
    coreutils
    restic
    jq
    fzf
    gawk
  ];
  meta.description = "Switch between the declared Minecraft servers and manage their backups.";

  text = ''
    declare -A DESCRIPTIONS=(
    ${descriptionArray}
    )

    declare -A UNITS=(
    ${unitArray}
    )

    declare -A DATA_DIRS=(
    ${dataDirArray}
    )

    SERVERS=(
    ${nameArray}
    )

    STATE_FILE=${lib.escapeShellArg activeServerFile}
    DATA_UID=${lib.escapeShellArg (toString dataUid)}
    DATA_GID=${lib.escapeShellArg (toString dataGid)}

    BACKUP_ENABLED=${lib.escapeShellArg (lib.boolToString backupEnabled)}
    BACKUP_REPOSITORY=${lib.escapeShellArg backupRepository}
    BACKUP_PASSWORD_FILE=${lib.escapeShellArg backupPasswordFile}
    BACKUP_MOUNT_POINT=${lib.escapeShellArg backupMountPoint}
    BACKUP_UNIT=${lib.escapeShellArg backupUnit}

    # Data directory -> server name, for the snapshot picker.
    DATA_DIR_MAP=${lib.escapeShellArg dataDirMap}

    # Background journalctl PID and restore staging dir, both cleaned up on exit.
    FOLLOWER=""
    STAGED=""

    cleanup() {
      unfollow_unit
      if [ -n "$STAGED" ]; then
        rm -rf "$STAGED"
        STAGED=""
      fi
    }
    trap cleanup EXIT
    trap 'cleanup; exit 130' INT
    trap 'cleanup; exit 143' TERM

    usage() {
      cat <<EOF
    Usage: mc-manage <command>

    Commands:
      status              List the declared servers, the active one marked with *
      switch <server>     Switch to <server>, showing the logs of both servers
      start|stop|restart  Act on the selected server and follow its logs
      backup              Run a backup of the server data now
      snapshots           List the snapshots in the backup repository
      restore <server>... Restore server data from a snapshot, picked with fzf
      repo                Show the backup repository status
      help                Show this message
    EOF
    }

    active_server() {
      if [ -f "$STATE_FILE" ]; then
        cat "$STATE_FILE"
      fi
    }

    require_root() {
      if [ "$(id -u)" -ne 0 ]; then
        echo "mc-manage: $1 needs root, run: sudo mc-manage $1" >&2
        exit 1
      fi
    }

    require_backup() {
      if [ "$BACKUP_ENABLED" != "true" ]; then
        echo "mc-manage: backups are not configured on this host" >&2
        exit 1
      fi
    }

    # Same st_dev-vs-parent test systemd's ConditionPathIsMountPoint makes.
    require_repo_mounted() {
      if [ -z "$BACKUP_MOUNT_POINT" ]; then
        return 0
      fi
      if [ "$(stat -c %d "$BACKUP_MOUNT_POINT")" = "$(stat -c %d "$(dirname "$BACKUP_MOUNT_POINT")")" ]; then
        echo "mc-manage: $BACKUP_MOUNT_POINT is not a mount point, refusing to back up" >&2
        exit 1
      fi
    }

    restic_cmd() {
      restic -r "$BACKUP_REPOSITORY" --password-file "$BACKUP_PASSWORD_FILE" "$@" </dev/null
    }

    cmd_status() {
      local active name mark
      active=$(active_server)

      for name in "''${SERVERS[@]}"; do
        if [ "$name" = "$active" ]; then
          mark="*"
        else
          mark=" "
        fi
        printf '%s %-12s %s\n' "$mark" "$name" "''${DESCRIPTIONS[$name]}"
      done
    }

    cmd_switch() {
      local target="$1"
      local name unit old_unit="" since

      if [ -z "$target" ]; then
        echo "mc-manage: switch needs a server name" >&2
        usage >&2
        exit 1
      fi

      if [ -z "''${UNITS[$target]+x}" ]; then
        echo "mc-manage: unknown server '$target'" >&2
        echo "Known servers: ''${SERVERS[*]}" >&2
        exit 1
      fi

      require_root "switch $target"

      since=$(date +%s)

      for name in "''${SERVERS[@]}"; do
        unit="''${UNITS[$name]}"
        if systemctl is-active --quiet "$unit"; then
          old_unit="$unit"
          break
        fi
      done

      # Follow the running server while it shuts down, so the switch shows its exit.
      if [ -n "$old_unit" ] && [ "$old_unit" != "''${UNITS[$target]}" ]; then
        follow_unit "$old_unit" "$since"
      fi

      # Starting the target stops the running one, they conflict.
      systemctl start "''${UNITS[$target]}"

      unfollow_unit

      printf '%s\n' "$target" >"$STATE_FILE"
      echo "Switched to $target (''${DESCRIPTIONS[$target]})"

      # Then follow the new server as it comes up. Ctrl-C to stop watching.
      journalctl --unit "''${UNITS[$target]}" --since "@$since" --follow --no-pager
    }

    cmd_selected() {
      local action="$1" target unit since
      target=$(active_server)

      if [ -z "$target" ]; then
        echo "mc-manage: no server selected, use: mc-manage switch <server>" >&2
        exit 1
      fi

      if [ -z "''${UNITS[$target]+x}" ]; then
        echo "mc-manage: selected server '$target' is not declared" >&2
        exit 1
      fi

      require_root "$action"

      unit="''${UNITS[$target]}"
      since=$(date +%s)

      follow_unit "$unit" "$since"
      systemctl "$action" "$unit"
      unfollow_unit

      if [ "$action" = "start" ] || [ "$action" = "restart" ]; then
        journalctl --unit "$unit" --since "@$since" --follow --no-pager
      fi
    }

    # `systemctl start` blocks, so stream the unit's journal while it works.
    # `--since` matters: `--follow` implies `-n 10`, so without it the tail of
    # the previous run scrolls past before this one writes anything.
    follow_unit() {
      journalctl --unit "$1" --since "@$2" --follow --no-pager &
      FOLLOWER=$!
    }

    unfollow_unit() {
      [ -n "$FOLLOWER" ] || return 0
      kill "$FOLLOWER" 2>/dev/null || true
      wait "$FOLLOWER" 2>/dev/null || true
      FOLLOWER=""
    }

    cmd_backup() {
      require_backup
      require_root "backup"
      require_repo_mounted

      local since rc=0
      since=$(date +%s)

      follow_unit "$BACKUP_UNIT" "$since"
      echo "Starting $BACKUP_UNIT, journal follows below."

      # Start the unit, not restic, so the flush runs exactly as it does on the timer.
      systemctl start "$BACKUP_UNIT" || rc=$?

      unfollow_unit

      if [ "$rc" -ne 0 ]; then
        echo "mc-manage: the backup failed" >&2
        exit 1
      fi
    }

    # One line per snapshot: the full id, then what the picker shows.
    snapshot_rows() {
      restic_cmd snapshots --json | jq -r --argjson map "$DATA_DIR_MAP" '
        sort_by(.time) | reverse | .[] |
        [ .id,
          .short_id,
          (.time[0:19] | sub("T"; " ")),
          ([ .paths[] | ($map[.] // .) ] | join(", ")) ] | @tsv'
    }

    cmd_snapshots() {
      require_backup
      require_root "snapshots"

      snapshot_rows | gawk -F'\t' '{ printf "%-10s %-20s %-24s %s\n", $2, $3, $4, $1 }'
    }

    cmd_restore() {
      require_backup
      require_root "restore"

      local name dir selected id confirm
      local -a targets=()

      if [ "$#" -eq 0 ]; then
        # No servers named, so pick them.
        local picked
        picked=$(printf '%s\n' "''${SERVERS[@]}" | fzf --header="Select the servers to restore (Tab for several, ESC to cancel)" --reverse --multi) || true
        if [ -z "$picked" ]; then
          echo "No server selected. Aborting."
          exit 0
        fi
        while IFS= read -r name; do
          [ -n "$name" ] && targets+=("$name")
        done <<<"$picked"
      else
        targets=("$@")
      fi

      for name in "''${targets[@]}"; do
        if [ -z "''${UNITS[$name]+x}" ]; then
          echo "mc-manage: unknown server '$name'" >&2
          echo "Known servers: ''${SERVERS[*]}" >&2
          exit 1
        fi
      done

      # Fail early if the repository cannot be read.
      restic_cmd snapshots --json >/dev/null

      if ! selected=$(snapshot_rows | fzf --delimiter=$'\t' --with-nth=2.. \
        --header="Select a snapshot to restore (ESC to cancel)" --reverse); then
        echo "No snapshot selected. Aborting."
        exit 0
      fi

      if [ -z "$selected" ]; then
        echo "No snapshot selected. Aborting."
        exit 0
      fi

      id=$(printf '%s\n' "$selected" | cut -f1)

      echo "Selected snapshot: $id"
      for name in "''${targets[@]}"; do
        dir="''${DATA_DIRS[$name]}"
        echo "  $name -> $dir"
      done

      read -rp "WARNING: This overwrites the server data. Continue? [y/N]: " confirm || confirm=""
      if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
        echo "Aborted."
        exit 0
      fi

      # The servers must not write while the data is being restored.
      for name in "''${SERVERS[@]}"; do
        systemctl stop "''${UNITS[$name]}" 2>/dev/null || true
      done

      for name in "''${targets[@]}"; do
        dir="''${DATA_DIRS[$name]}"

        # Restoring onto the target re-owns parents it walks down; stage alongside it.
        STAGED=$(mktemp -d "$(dirname "$dir")/.mc-restore-XXXXXX")

        echo "==> Restoring $name from snapshot $id..."
        if ! restic_cmd restore "$id" --target "$STAGED" --include "$dir"; then
          echo "mc-manage: the restore of $name reported an error, checking the result" >&2
        fi

        if [ ! -d "$STAGED$dir" ]; then
          echo "mc-manage: the snapshot has no data for $name, nothing restored" >&2
          exit 1
        fi

        # `chown` settles ownership; `install` only ensures the directory exists.
        install -d -o "$DATA_UID" -g "$DATA_GID" "$dir" || true
        cp -a "$STAGED$dir/." "$dir/"
        chown -R "$DATA_UID:$DATA_GID" "$dir"
        rm -rf "$STAGED"
        STAGED=""
      done

      local resume
      resume=$(active_server)
      if [ -n "$resume" ]; then
        read -rp "Restore complete. Start $resume now? [y/N]: " confirm || confirm=""
        if [[ "$confirm" =~ ^[Yy]$ ]]; then
          systemctl start "''${UNITS[$resume]}"
        fi
      else
        echo "Restore complete. Select a server with: mc-manage switch <server>"
      fi
    }

    cmd_repo() {
      require_backup
      require_root "repo"

      local json stats count last last_time paths dir name covered size

      json=$(restic_cmd snapshots --json)
      stats=$(restic_cmd stats --mode raw-data --json 2>/dev/null || echo '{}')

      count=$(printf '%s' "$json" | jq 'length')
      last=$(printf '%s' "$json" | jq -r 'sort_by(.time) | last | .short_id // "-"')
      last_time=$(printf '%s' "$json" | jq -r 'sort_by(.time) | last | .time[0:19] // "-" | sub("T"; " ")')
      paths=$(printf '%s' "$json" | jq -r 'sort_by(.time) | last | .paths[]? // empty')

      echo "Repository:  $BACKUP_REPOSITORY"
      echo "Snapshots:   $count"
      echo "Last backup: $last_time ($last)"

      size=$(printf '%s' "$stats" | jq -r '.total_size // 0')
      echo "Repo size:   $(numfmt --to=iec --suffix=B "$size")"

      local uncompressed blobs ratio
      uncompressed=$(printf '%s' "$stats" | jq -r '.total_uncompressed_size // 0')
      blobs=$(printf '%s' "$stats" | jq -r '.total_blob_count // 0')
      ratio=$(printf '%s' "$stats" | jq -r '.compression_ratio // 0 | . * 100 | round')
      echo "Uncompressed: $(numfmt --to=iec --suffix=B "$uncompressed")"
      echo "Blobs:        $blobs"
      echo "Compression:  ''${ratio}%"

      echo
      echo "Server coverage in the latest snapshot:"
      for name in "''${SERVERS[@]}"; do
        dir="''${DATA_DIRS[$name]}"
        covered="NO"
        while IFS= read -r path; do
          if [ "$path" = "$dir" ]; then
            covered="yes"
            break
          fi
        done <<<"$paths"
        printf '  %-12s %-45s %s\n' "$name" "$dir" "$covered"
      done
    }

    case "''${1-}" in
      status)
        cmd_status
        ;;
      switch)
        shift
        cmd_switch "''${1-}"
        ;;
      start | stop | restart)
        cmd_selected "$1"
        ;;
      backup)
        cmd_backup
        ;;
      snapshots)
        cmd_snapshots
        ;;
      restore)
        shift
        cmd_restore "$@"
        ;;
      repo)
        cmd_repo
        ;;
      help | --help | -h)
        usage
        ;;
      "")
        usage
        ;;
      *)
        # Bare server name is shorthand for `switch`.
        cmd_switch "''${1-}"
        ;;
    esac
  '';
}
