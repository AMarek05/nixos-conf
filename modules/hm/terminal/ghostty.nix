{ config, lib, ... }:
{
  config = lib.mkIf (lib.my.isEnabled config "hmModules" "terminal.ghostty") {
    programs.ghostty = {
      enable = true;
      settings = {
        # theme = "TokyoNight Night";
        theme = "Catppuccin Mocha";

        window-padding-x = 5;
        window-padding-y = 5;
        window-padding-balance = true;

        clipboard-read = "allow";

        font-size = 11.35;
        font-family = "MartianMono Nerd Font Propo";
        # adjust-cell-height = "-15%";

        app-notifications = false;
        shell-integration-features = "ssh-env,ssh-terminfo,cursor,sudo,title";

        background-opacity = 0.92;
        background-blur = true;
      };
      enableZshIntegration = true;
    };
  };
}
