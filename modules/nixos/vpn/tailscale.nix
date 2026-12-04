{
  lib,
  config,
  pkgs,
  ...
}:
{
  config = lib.mkIf (lib.my.isEnabled config "nixosModules" "vpn.tailscale") {
    services.tailscale = {
      enable = true;
      useRoutingFeatures = "client";

      extraUpFlags = [ "--accept-routes" ];
    };

    environment.systemPackages = with pkgs; [ tailscale ];
  };
}
