{
  openssh,
  tmux,
  writeShellScriptBin,
}:

writeShellScriptBin "agy-chat" ''
  set -euo pipefail

  ssh_host="''${AGY_CHAT_SSH_HOST:-nixos-server}"
  tmux_session="''${AGY_CHAT_TMUX_SESSION:-agy-chat}"
  agy_target="''${AGY_CHAT_AGY_TARGET:-agy@agy}"
  agy_cmd="''${AGY_CHAT_AGY_CMD:-agy}"

  inner_args=()
  for a in "$@"; do
    inner_args+=("''${a@Q}")
  done

  exec ${openssh}/bin/ssh -t "$ssh_host" \
    ${tmux}/bin/tmux new-session -A -s "$tmux_session" \
    "${openssh}/bin/ssh -t $agy_target $agy_cmd ''${inner_args[*]}"
''
