{
  pkgs,
  lib,
  config,
  ...
}:
{
  config = lib.mkIf (lib.my.isEnabled config "hmModules" "apps.packages.productivity") {
    home.packages = with pkgs; [
      antigravity-hub
      antigravity-cli

      dbeaver-bin
      libreoffice-stable

      remmina

      alacarte
      kdePackages.okular

      intellij-idea
      rust-rover

      custom.clipside
      custom.sqldeveloper

      thunderbird
    ];
  };
}
