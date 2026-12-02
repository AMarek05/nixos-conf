{
  pkgs,
  config,
  lib,
  ...
}:
{
  config = lib.mkIf (lib.my.isEnabled config "hmModules" "user.env") {
    xdg.enable = true;
    xdg.portal.xdgOpenUsePortal = true;

    xdg.mimeApps = {
      enable = true;
      defaultApplications = {
        "inode/directory" = [ "org.kde.dolphin.desktop" ];
        "text/plain" = [ "org.kde.kate.desktop" ];
      }
      // (lib.genAttrs [
        "text/html"
        "text/xml"
        "application/xhtml+xml"
        "application/vnd.mozilla.xul+xml"
        "x-scheme-handler/http"
        "x-scheme-handler/https"
        "x-scheme-handler/about"
        "x-scheme-handler/unknown"
      ] (_: "zen-beta.desktop"));
    };

    home.sessionVariables = {
      SHELL = "${pkgs.zsh}/bin/zsh";

      EDITOR = "nvim";
      VISUAL = "nvim";

      QS_ICON_THEME = "Dracula";

      ANDROID_USER_HOME = "${config.xdg.dataHome}/android";

      CARGO_HOME = "${config.xdg.dataHome}/cargo";
      RUSTUP_HOME = "${config.xdg.dataHome}/rustup";

      NPM_CONFIG_USERCONFIG = "${config.xdg.configHome}/npm/npmrc";
      NPM_CONFIG_CACHE = "${config.xdg.cacheHome}/npm";
    };
  };
}
