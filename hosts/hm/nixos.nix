{ pkgs, lib, ... }:
{
  imports = [
    ./common.nix
  ];

  programs.caelestia.settings.general.idle.timeouts = lib.mkForce [
    {
      timeout = 600;
      idleAction = "dpms off";
      returnAction = "dpms on";
    }
  ];

  hmModules.hyprland.monitors = lib.mkForce [
    {
      output = "";
      mode = "1920x1080@74.97";
      position = "auto";
      scale = 1;
    }
  ];

  programs.obs-studio = {
    enable = true;
    package = pkgs.obs-studio.override { cudaSupport = true; };
    plugins = with pkgs.obs-studio-plugins; [
      obs-aitum-multistream
      obs-pipewire-audio-capture
      obs-vkcapture
    ];
  };

  home.packages = with pkgs; [
    vdpauinfo
    custom.jackify
    custom.f95-library
  ];
}
