{ lib, ... }:

lib.my.mkHostModules {
  namespace = "hmModules";
  basePath = ./.;
  entries = [
    {
      name = "user";
      sub = [
        "env"
        "git"
        "ssh"
        "util"
        {
          name = "programming";
          sub = [
            "rust"
            "jupyter"
          ];
        }
        "wine"
      ];
    }
    {
      name = "apps";
      sub = [
        "kdeApps"
        "forge"
        "nvf"
        "stylix"
        {
          name = "packages";
          sub = [
            "browsers"
            "gaming"
            "media"
            "productivity"
            "system"
          ];
        }
      ];
    }
    "caelestia"
    {
      name = "hyprland";
      sub = [
        "animations"
        {
          name = "binds";
          createOption = false;
        }
        "display"
        "onStart"
        "windowrules"
      ];
    }
    {
      name = "shell";
      sub = [
        "links"
        {
          name = "starship";
          optional = true;
        }
        "zsh"
      ];
    }
    {
      name = "terminal";
      sub = [
        "ghostty"
        "man"
        "tmux"
      ];
    }
  ];
}
