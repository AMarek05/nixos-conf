{
  lib,
  config,
  pkgs,
  ...
}:
{
  imports = [ ./rust.nix ];

  config = lib.mkIf (lib.my.isEnabled config "hmModules" "user.programming") {
    home.packages = with pkgs; [
      custom.sqldeveloper
      custom.mmx-cli

      nodejs
      zig
      R

      gnumake
      cmake
      parallel
      shellcheck
      python3
      gcc
    ];

    programs.java = {
      enable = true;
      package = pkgs.openjdk25;
    };
  };
}
