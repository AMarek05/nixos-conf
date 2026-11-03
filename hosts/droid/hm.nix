{
  pkgs,
  ...
}:

{
  home.stateVersion = "25.11";

  home.packages = with pkgs; [
    bat
    btop
    fzf
  ];

  programs.git = {
    enable = true;

    settings = {
      user.name = "Adam Marek";
      user.email = "amarek.git@gmail.com";
      init.defaultBranch = "main";
      push.autoSetupRemote = true;
    };
  };
}
