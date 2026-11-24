# Packages in ./src — the single source of truth for `pkgs.custom`.
{
  pkgs ?
    let
      lock = builtins.fromJSON (builtins.readFile ./flake.lock);
      nixpkgs = fetchTree lock.nodes.${lock.nodes.root.inputs.nixpkgs}.locked;
    in
    import nixpkgs { config.allowUnfree = true; },
}:

let
  inherit (pkgs) lib;
  srcDir = ./src;
in
lib.mapAttrs' (
  name: type:
  let
    pkgName = if type == "directory" then name else lib.removeSuffix ".nix" name;
  in
  lib.nameValuePair pkgName (pkgs.callPackage (srcDir + "/${name}") { })
) (builtins.readDir srcDir)
