{
  inputs,
  config,
  lib,
  ...
}:
{
  imports = [
    inputs.forge.homeManagerModules.default
  ];

  config = lib.mkIf (lib.my.isEnabled config "hmModules" "apps.forge") {
    forge = {
      enable = true;

      githubUser = "AMarek05";
      editor = "nvim";
    };
  };
}
