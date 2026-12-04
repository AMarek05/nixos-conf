{
  lib,
  config,
  pkgs,
  ...
}:
{
  config = lib.mkIf (lib.my.isEnabled config "nixosModules" "security.sandbox") {
    services.flatpak.enable = true;

    virtualisation.podman = {
      enable = true;
      dockerCompat = true;
      defaultNetwork.settings.dns_enabled = true;
    };
  };
}
