{
  lib,
  config,
  pkgs,
  ...
}:
{
  config = lib.mkIf (lib.my.isEnabled config "nixosModules" "desktop.tty") {
    fonts.packages = [ pkgs.nerd-fonts.martian-mono ];

    services.kmscon = {
      enable = true;
      config = {
        font-name = "MartianMono Nerd Font";
        font-size = lib.mkDefault 24;
        hwaccel = true;
      };
    };
  };
}
