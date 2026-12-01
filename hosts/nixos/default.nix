{
  pkgs,
  inputs,
  lib,
  ...
}:
{
  imports = [
    inputs.nix-index-database.nixosModules.default

    ./conf.nix
    ../../modules/nixos/default.nix
  ];

  programs.nix-index-database = {
    enable = true;
    comma.enable = true;
  };

  programs.nix-index.enableZshIntegration = lib.mkForce false;
  programs.nix-index.enableBashIntegration = lib.mkForce false;

  environment.systemPackages = with pkgs; [
    nix-visualize
    nix-tree
  ];

  systemd.services."systemd-userdb".enable = false;
  systemd.services."systemd-homed".enable = false;

  systemd.sockets."systemd-userdb".enable = false;

  time.timeZone = lib.mkDefault "Europe/Warsaw";
}
