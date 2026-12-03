{
  lib,
  pkgs,
  config,
  ...
}:
{
  config = lib.mkIf (lib.my.isEnabled config "nixosModules" "system.nix-ld") {
    programs.nix-ld.enable = true;
    programs.nix-ld.libraries = with pkgs; [
      stdenv.cc.cc.lib

      zlib
      glib

      libwebp

      SDL2
      SDL2_image
      SDL2_ttf
      SDL2_mixer

      libpng
      libjpeg
      ffmpeg

      freetype

      fontconfig
      libX11
      libXext
      libXrender
      libXcursor
      libXrandr
      libXinerama
      libXi
      libXScrnSaver
      libxcb
      libxcb-cursor

      libglvnd

      alsa-lib
      pulseaudio

      glew
      glfw
      gtk3

      dbus
      expat
      libxft
    ];
  };
}
