{
  inputs,
  pkgs,
  lib,
  config,
  ...
}:

{
  imports = [
    inputs.stylix.homeModules.stylix
  ];

  config = lib.mkIf (lib.my.isEnabled config "hmModules" "apps.stylix") {
    gtk.gtk4.theme = lib.mkForce null;

    home.pointerCursor.enable = true;

    stylix = {
      enable = true;

      enableReleaseChecks = false;

      # base16Scheme = "${pkgs.base16-schemes}/share/themes/tokyo-night-dark.yaml";
      base16Scheme = "${pkgs.base16-schemes}/share/themes/catppuccin-mocha.yaml";

      polarity = "dark";

      # Change to match about:profiles
      targets.zen-browser.profileNames = [ "adam" ];

      targets.gtk.enable = true;
      targets.gnome.enable = true;
      targets.qt.enable = true;

      targets.starship.enable = false;
      targets.firefox.enable = false;

      targets.ghostty.enable = false;
      targets.tmux.enable = false;

      targets.nvf.transparentBackground = true;

      # broken
      stylix.targets.wayprompt.enable = false;

      cursor = {
        package = pkgs.bibata-cursors;
        name = "Bibata-Modern-Classic";
        size = 24;
      };

      icons = {
        enable = true;
        package = pkgs.dracula-icon-theme;
        dark = "Dracula";
        light = "Dracula";
      };

      fonts = {
        monospace = {
          package = pkgs.nerd-fonts._0xproto;
          name = "0xProto Nerd Font";
        };
      };
    };
  };
}
