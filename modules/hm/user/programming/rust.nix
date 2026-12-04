{
  pkgs,
  lib,
  config,
  ...
}:
{
  config = lib.mkIf (lib.my.isEnabled config "hmModules" "user.programming.rust") {
    home.packages = with pkgs; [
      cargo
      rustc
      rust-analyzer
      clippy
      rustfmt
    ];

    home.sessionVariables = {
      RUST_SRC_PATH = "${pkgs.rustPlatform.rustLibSrc}";
    };
  };
}
