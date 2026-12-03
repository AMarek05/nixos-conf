{
  lib,
  config,
  pkgs,
  ...
}:
{
  config = lib.mkIf (lib.my.isEnabled config "nixosModules" "system.packages") {
    environment.systemPackages = with pkgs; [
      vim
      git
      man-pages
      rclone
      gparted-full
      android-tools
      openssl
      jq
    ];
  };
}
