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

      flakesRepo = "https://git.amarek.pl/amarek-inc/forge-flakes.git";
      editor = "nvim";
      autoPull.enable = true;
    };
  };
}
