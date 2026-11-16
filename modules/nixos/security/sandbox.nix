{
  lib,
  config,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.nixosModules.security.sandbox.enable {
    services.flatpak.enable = true;

    virtualisation.podman = {
      enable = true;
      dockerCompat = true;
      defaultNetwork.settings.dns_enabled = true;
    };
  };
}
