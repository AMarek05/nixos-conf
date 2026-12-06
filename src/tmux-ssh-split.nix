{
  lib,
  tmuxPlugins,
  fetchFromGitHub,
  bash,
  nix-update-script,
}:

tmuxPlugins.mkTmuxPlugin {
  pluginName = "ssh-split";
  rtpFilePath = "ssh-split.tmux";
  version = "0-unstable-2026-11-01";

  src = fetchFromGitHub {
    owner = "pschmitt";
    repo = "tmux-ssh-split";
    rev = "0d951c01564f71c53206957edf527b8c7892857c";
    hash = "sha256-YLqo5QC6ig1nWsCpRRKJ132jm+Jre18NQY1BdueMMMc=";
  };

  buildInputs = [ bash ];

  # Support two-line prompts (e.g. Powerlevel10k, Starship) in the PS1 fallback
  # by scanning the last two non-empty lines bottom-up.
  postPatch = ''
    substituteInPlace scripts/tmux-ssh-split.sh \
      --replace-fail \
        "line=\$(tmux capture-pane -p | sed '/^$/d' | tail -1)" \
        "while IFS= read -r line; do" \
      --replace-fail \
        'echo "Failed to extract path from PS1" >&2' \
        "done < <(tmux capture-pane -p | sed '/^$/d' | tail -2 | tac)
  echo \"Failed to extract path from PS1\" >&2"
  '';

  passthru.updateScript = nix-update-script {
    extraArgs = [ "--version=branch" ];
  };

  meta = {
    description = "TMUX plugin that enables seamless SSH splits";
    homepage = "https://github.com/pschmitt/tmux-ssh-split";
    license = lib.licenses.gpl3Only;
    platforms = lib.platforms.unix;
  };
}
