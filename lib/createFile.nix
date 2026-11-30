{ lib }:
let
  createFile =
    path:
    let
      isAbs = lib.hasPrefix "/" path;
      relPath = lib.removePrefix "~/" path;
      shellPath = if isAbs then lib.escapeShellArg path else "\"$HOME\"/${lib.escapeShellArg relPath}";
      script = ''
        target=${shellPath}
        mkdir -p "$(dirname "$target")"
        if [ ! -e "$target" ]; then
          touch "$target"
        fi
      '';
    in
    if lib ? hm then
      lib.hm.dag.entryAfter [ "writeBoundary" ] script
    else
      {
        before = [ ];
        after = [ "writeBoundary" ];
        data = script;
      };
in
createFile
