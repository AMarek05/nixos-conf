{ pkgs, ... }:
{
  imports = [
    ./pangolin.nix
    ./minecraft.nix
    ./backup.nix

    ../conf.nix
  ];

  environment.systemPackages = with pkgs; [ nh ];
  environment.sessionVariables = {
    NH_FLAKE = "/home/adam/sys";
  };
}
