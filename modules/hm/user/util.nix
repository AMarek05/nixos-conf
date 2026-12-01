{
  config,
  lib,
  pkgs,
  ...
}:
{
  config = lib.mkIf (lib.my.isEnabled config "hmModules" "user.util") {
    home.packages = with pkgs; [
      file
      zip
      unzip
      unrar
      _7zz
      zstd
      pv

      brightnessctl
      playerctl
      acpi

      tldr

      nh
      nvd
      cachix

      emacs
      pandoc

      wl-clipboard
      bat
      imv
      fzf
      fd
      ripgrep

      wget2
      nauty

      fastfetch

      gcc

      pkgs.custom.kanban-tail
      pkgs.custom.hermes-chat
      pkgs.custom.agy-chat
    ];

    programs.btop = {
      enable = true;
      settings = {
        color_theme = lib.mkForce "tokyo-night";
        theme_background = lib.mkForce false;
        vim_keys = true;
      };
    };
  };
}
