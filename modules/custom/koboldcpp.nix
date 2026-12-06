{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.koboldcpp;

  useHuggingFace = cfg.model.path == null;

  modelPath =
    if cfg.model.path != null then
      toString cfg.model.path
    else
      "${cfg.modelsDir}/${lib.replaceStrings [ "/" ] [ "__" ] cfg.model.repo}/${cfg.model.file}";

  hfUrl = "https://huggingface.co/${cfg.model.repo}/resolve/${cfg.model.revision}/${cfg.model.file}?download=true";

  fetchScript = pkgs.writeShellApplication {
    name = "koboldcpp-fetch-model";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
      pkgs.gawk
    ];
    text = ''
      set -euo pipefail

      target=${lib.escapeShellArg modelPath}
      expected_sha=${lib.escapeShellArg (if cfg.model.sha256 != null then cfg.model.sha256 else "")}
      marker="''${target}.sha256"

      mkdir -p "$(dirname "$target")"

      if [[ -f "$target" ]]; then
        if [[ -z "$expected_sha" ]]; then
          echo "Model already present at $target"
          exit 0
        fi
        if [[ -f "$marker" ]] && [[ "$(cat "$marker")" == "$expected_sha" ]]; then
          echo "Model already present and verified at $target"
          exit 0
        fi
        echo "Verifying existing model at $target..."
        actual_sha="$(sha256sum "$target" | awk '{print $1}')"
        if [[ "$actual_sha" == "$expected_sha" ]]; then
          printf '%s\n' "$expected_sha" > "$marker"
          echo "Verification passed."
          exit 0
        fi
        echo "Checksum mismatch (got $actual_sha, expected $expected_sha); re-downloading."
        rm -f "$target" "$marker"
      fi

      part="''${target}.part"
      url=${lib.escapeShellArg hfUrl}
      echo "Fetching ${cfg.model.repo}/${cfg.model.file} (${cfg.model.revision}) from HuggingFace..."

      auth_args=()
      if [[ -n "''${HF_TOKEN:-}" ]]; then
        auth_args=(--header "Authorization: Bearer $HF_TOKEN")
      fi

      total_bytes="$(
        curl --head --silent --location "''${auth_args[@]}" "$url" \
          | awk 'BEGIN{IGNORECASE=1} /^content-length:/ {gsub(/\r/, "", $2); len=$2} END{print len+0}'
      )"

      curl_args=(
        --fail
        --silent
        --show-error
        --location
        --retry 5
        --retry-delay 5
        --continue-at -
        --output "$part"
        "''${auth_args[@]}"
      )

      curl "''${curl_args[@]}" "$url" &
      curl_pid=$!
      trap 'kill "$curl_pid" 2>/dev/null || true' INT TERM

      interval=5
      prev_bytes=0
      if [[ -f "$part" ]]; then
        prev_bytes="$(stat -c%s "$part" 2>/dev/null || echo 0)"
      fi

      while kill -0 "$curl_pid" 2>/dev/null; do
        sleep "$interval" &
        wait $! 2>/dev/null || true
        kill -0 "$curl_pid" 2>/dev/null || break

        if [[ -f "$part" ]]; then
          cur_bytes="$(stat -c%s "$part" 2>/dev/null || echo 0)"
          speed_mib="$(awk -v d="$((cur_bytes - prev_bytes))" -v t="$interval" 'BEGIN{printf "%.1f", (d / t) / 1048576}')"
          cur_h="$(numfmt --to=iec-i --suffix=B "$cur_bytes")"
          if (( total_bytes > 0 )); then
            pct="$((cur_bytes * 100 / total_bytes))"
            total_h="$(numfmt --to=iec-i --suffix=B "$total_bytes")"
            echo "Download progress: ''${cur_h} / ''${total_h} (''${pct}%) @ ''${speed_mib} MiB/s"
          else
            echo "Download progress: ''${cur_h} @ ''${speed_mib} MiB/s"
          fi
          prev_bytes="$cur_bytes"
        fi
      done

      wait "$curl_pid"
      trap - INT TERM

      if [[ -n "$expected_sha" ]]; then
        echo "Verifying sha256 checksum..."
        actual_sha="$(sha256sum "$part" | awk '{print $1}')"
        if [[ "$actual_sha" != "$expected_sha" ]]; then
          echo "Checksum mismatch! Expected $expected_sha, got $actual_sha" >&2
          rm -f "$part"
          exit 1
        fi
      fi

      mv "$part" "$target"
      if [[ -n "$expected_sha" ]]; then
        printf '%s\n' "$expected_sha" > "$marker"
      fi
      echo "Model ready at $target"
    '';
  };

  launchArgs =
    [
      "--skiplauncher"
      "--host"
      cfg.host
      "--port"
      (toString cfg.port)
      "--model"
      modelPath
      "--gpulayers"
      (toString cfg.gpuLayers)
      "--contextsize"
      (toString cfg.contextSize)
      "--quantkv"
      (toString cfg.quantKv)
    ]
    ++ lib.optional cfg.useCuda "--usecuda"
    ++ lib.optional (!cfg.flashAttention) "--noflashattention"
    ++ lib.optional cfg.useSwa "--useswa"
    ++ lib.optional (!cfg.useSwa) "--noswa"
    ++ lib.optional cfg.jinja "--jinja"
    ++ cfg.extraArgs;
in
{
  options.services.koboldcpp = {
    enable = lib.mkEnableOption "KoboldCpp local LLM inference server";

    package = lib.mkPackageOption pkgs "koboldcpp" { };

    autoStart = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to start koboldcpp automatically at boot. Set to false on
        gaming/workstation hosts so the model does not occupy GPU VRAM until
        started manually with `systemctl start koboldcpp`.
      '';
    };

    host = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Address to bind KoboldCpp to.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 5001;
      description = "TCP port for KoboldCpp (serves KoboldAI API, OpenAI API, and Web UI).";
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Open the KoboldCpp TCP port on all interfaces in the firewall.";
    };

    openTailscaleFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Open the KoboldCpp TCP port on the tailscale0 interface only.";
    };

    user = lib.mkOption {
      type = lib.types.str;
      default = "koboldcpp";
      description = "System user to run KoboldCpp as.";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = "koboldcpp";
      description = "System group to run KoboldCpp as.";
    };

    modelsDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/koboldcpp/models";
      description = "Directory where GGUF models fetched from HuggingFace are cached.";
    };

    environmentFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Optional systemd EnvironmentFile (e.g. for HF_TOKEN when fetching gated HuggingFace repos).";
    };

    model = {
      repo = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "HauhauCS/Gemma4-26B-A4B-Uncensored-HauhauCS-Balanced";
        description = "HuggingFace repository ID (<owner>/<repo>) to fetch the GGUF model from.";
      };

      file = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "Gemma4-26B-A4B-Uncensored-HauhauCS-Balanced-IQ4_XS.gguf";
        description = "GGUF filename within the HuggingFace repository.";
      };

      revision = lib.mkOption {
        type = lib.types.str;
        default = "main";
        description = "Git revision (branch, tag, or commit) in the HuggingFace repository.";
      };

      sha256 = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Optional lowercase hex SHA-256 checksum to verify the downloaded GGUF against.";
      };

      path = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
        description = "Explicit path to a local GGUF file. When set, skips HuggingFace fetching.";
      };
    };

    gpuLayers = lib.mkOption {
      type = lib.types.int;
      default = 99;
      description = "Number of transformer layers to offload to the GPU (--gpulayers).";
    };

    useCuda = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Use NVIDIA CUDA backend (--usecuda).";
    };

    contextSize = lib.mkOption {
      type = lib.types.int;
      default = 16384;
      description = "Context window length in tokens (--contextsize).";
    };

    quantKv = lib.mkOption {
      type = lib.types.enum [
        0
        1
        2
        3
      ];
      default = 1;
      description = "KV cache quantization level (--quantkv): 0=f16, 1=q8_0, 2=q4_0, 3=bf16.";
    };

    flashAttention = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Keep Flash Attention enabled (passes --noflashattention when false).";
    };

    useSwa = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable Sliding Window Attention (--useswa), significantly reducing VRAM for Gemma 4.";
    };

    jinja = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable Jinja chat template processing (--jinja), recommended for Gemma 4.";
    };

    extraArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Extra command-line flags passed to koboldcpp.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.model.path != null || (cfg.model.repo != null && cfg.model.file != null);
        message = "services.koboldcpp: either model.path or both model.repo and model.file must be set.";
      }
    ];

    users.users.${cfg.user} = {
      isSystemUser = true;
      group = cfg.group;
      extraGroups = [
        "video"
        "render"
      ];
    };

    users.groups.${cfg.group} = { };

    systemd.tmpfiles.rules = [
      "d ${cfg.modelsDir} 0750 ${cfg.user} ${cfg.group} -"
    ];

    networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall [ cfg.port ];
    networking.firewall.interfaces.tailscale0.allowedTCPPorts = lib.mkIf cfg.openTailscaleFirewall [
      cfg.port
    ];

    systemd.services.koboldcpp = {
      description = "KoboldCpp local LLM inference server";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      wantedBy = lib.optionals cfg.autoStart [ "multi-user.target" ];

      serviceConfig = {
        User = cfg.user;
        Group = cfg.group;
        StateDirectory = "koboldcpp";
        ReadWritePaths = [ cfg.modelsDir ];

        # First-time GGUF downloads (~14 GB) can take several minutes.
        TimeoutStartSec = "infinity";

        ExecStartPre = lib.optional useHuggingFace (lib.getExe fetchScript);
        ExecStart = "${lib.getExe cfg.package} ${lib.escapeShellArgs launchArgs}";

        Restart = "on-failure";
        RestartSec = "5s";

        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        LockPersonality = true;
        RestrictNamespaces = true;
      }
      // lib.optionalAttrs (cfg.environmentFile != null) {
        EnvironmentFile = cfg.environmentFile;
      };
    };
  };
}
