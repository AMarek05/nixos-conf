{
  lib,
  config,
  pkgs,
  ...
}:
{
  # Cross-cutting security config: polkit + udev packages.
  # Sub-modules (gnupg, tpm2, keyring) are auto-imported.
  config = lib.mkIf (lib.my.isEnabled config "nixosModules" "security") {
    security.polkit.enable = true;

    services.udev.packages = with pkgs; [
      avrdude
    ];
  };
}
