{
  pkgs,
  config,
  lib,
  ...
}:
{
  config = lib.mkIf (lib.my.isEnabled config "hmModules" "apps.kdeApps") {
    home.packages = with pkgs.kdePackages; [
      (pkgs.symlinkJoin {
        name = "dolphin-xcb";
        paths = [ dolphin ];
        nativeBuildInputs = [ pkgs.makeWrapper ];
        postBuild = ''
          wrapProgram $out/bin/dolphin \
            --set QT_QPA_PLATFORM xcb
        '';
      })

      dolphin-plugins
      kio
      kio-extras
      ffmpegthumbs

      kate
    ];
  };
}
