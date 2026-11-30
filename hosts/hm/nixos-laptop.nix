{ lib, pkgs, ... }:
{
  imports = [
    ./common.nix
  ];

  programs.zsh.shellAliases = {
    nhh = lib.mkForce "nh home switch --cores 4 --max-jobs 1";
  };

  hmModules.hyprland = {
    settings.input.touchpad = {
      natural_scroll = true;
      scroll_factor = 0.3;
    };
  };

  home.packages = with pkgs; [ obs-studio ];
}
