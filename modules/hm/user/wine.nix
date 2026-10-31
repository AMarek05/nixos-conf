{
  lib,
  config,
  pkgs,
  ...
}:
{
  config = lib.mkIf (lib.my.isEnabled config "hmModules" "user.wine") {
    home.packages = with pkgs; [
      wineWow64Packages.stableFull
      winetricks
    ];
  };
}
