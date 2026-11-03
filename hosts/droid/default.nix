{
  config,
  lib,
  pkgs,
  ...
}:

{
  user.userName = "adam";

  environment.packages = with pkgs; [
    curl
    fd
    git
    jq
    nano
    ripgrep
    tmux
    tree
    zsh
  ];

  environment.etcBackupExtension = ".bak";

  system.stateVersion = "24.05";

  nix.extraOptions = ''
    experimental-features = nix-command flakes
  '';

  time.timeZone = "Europe/Warsaw";

  home-manager = {
    backupFileExtension = "hm-bak";
    useGlobalPkgs = true;

    config = ./hm.nix;
  };
}
