{
  description = "My NixOS Flake Configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:NixOS/nixpkgs/nixos-26.05";

    nixos-wsl.url = "github:nix-community/NixOS-WSL/main";

    nix-on-droid = {
      url = "github:nix-community/nix-on-droid";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    hyprland = {
      url = "github:hyprwm/Hyprland";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    stylix = {
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nvf = {
      url = "github:notashelf/nvf";
    };

    caelestia-shell = {
      url = "github:caelestia-dots/shell";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    forge = {
      url = "git+https://git.amarek.pl/amarek-inc/forge.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    aagl = {
      url = "github:ezKEa/aagl-gtk-on-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    flake-parts.url = "github:hercules-ci/flake-parts";

    hermes-agent = {
      url = "github:NousResearch/hermes-agent";
      inputs.flake-parts.follows = "flake-parts";
    };

    fff = {
      url = "github:dmtrKovalenko/fff";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    attic = {
      url = "github:zhaofengli/attic";

      inputs.nixpkgs.follows = "nixpkgs";
      inputs.nixpkgs-stable.follows = "nixpkgs-stable";
      inputs.flake-parts.follows = "flake-parts";
    };
  };

  outputs =
    inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } (
      let
        mkLib =
          nixpkgs:
          nixpkgs.lib.extend (
            final: prev:
            (removeAttrs inputs.home-manager.lib [ "homeManagerConfiguration" ])
            // {
              my = {
                toLua = import ./lib/toLua.nix { lib = final; };

                inherit ((import final.my.modules.modules { lib = final; }))
                  isEnabled
                  mkHostModules
                  ;

                modules = final.mapAttrs' (
                  name: _: final.nameValuePair (final.removeSuffix ".nix" name) (./modules/custom + "/${name}")
                ) (builtins.readDir ./modules/custom);

                patches = {
                  qs = ./patches/quickshell-monitor-fix.patch;
                  caelestia = ./patches/caelestia-calc-equals.patch;
                };
              };
            }
          );

        lib = mkLib inputs.nixpkgs;

        hosts = {
          "nixos" = {
            nixpkgs = inputs.nixpkgs;
            system = "x86_64-linux";
          };
          "nixos-laptop" = {
            nixpkgs = inputs.nixpkgs;
            system = "x86_64-linux";
          };
          "nixos-server" = {
            nixpkgs = inputs.nixpkgs;
            system = "x86_64-linux";
          };
          "nixos-wsl" = {
            nixpkgs = inputs.nixpkgs;
            system = "x86_64-linux";
          };
          "nixos-oci" = {
            nixpkgs = inputs.nixpkgs-stable;
            system = "aarch64-linux";
          };
        };

        overlays = [
          (
            final: prev:
            let
              system = prev.stdenv.hostPlatform.system;
              hyprland = inputs.hyprland.packages.${system}.hyprland;
            in
            {
              grimblast = prev.grimblast.override {
                hyprland = hyprland;
              };

              hyprmoncfg = prev.hyprmoncfg.override {
                hyprland = hyprland;
              };

              hermes-agent = inputs.hermes-agent.packages.${system}.default;
            }
          )
          (final: prev: {
            custom =
              let
                inherit (prev) lib;
                srcDir = ./src;

                entries = builtins.readDir srcDir;
              in
              lib.mapAttrs' (
                name: type:
                let
                  pkgName = if type == "directory" then name else lib.removeSuffix ".nix" name;
                  path = srcDir + "/${name}";
                in
                lib.nameValuePair pkgName (final.callPackage path { })
              ) entries;
          })
        ];

        commonImports = [
          inputs.sops-nix.nixosModules.sops
          inputs.nix-index-database.nixosModules.default
        ];

        mkNixos =
          name:
          { nixpkgs, system }:
          nixpkgs.lib.nixosSystem {
            inherit system;
            specialArgs = {
              inherit inputs;
              lib = mkLib nixpkgs;
            };
            modules = [
              { nixpkgs.overlays = overlays; }

              ./modules/nixos/default.nix
              ./hosts/nixos/${name}.nix
            ]
            ++ commonImports;
          };

        mkHm =
          name:
          { nixpkgs, system }:
          inputs.home-manager.lib.homeManagerConfiguration {
            pkgs = import nixpkgs {
              inherit system overlays;
              config.allowUnfree = true;
            };
            modules = [
              ./hosts/hm/${name}.nix
            ];
            extraSpecialArgs = {
              inherit inputs;
              lib = mkLib nixpkgs;
              osConfig = nixosCfgs.${name}.config;

              osConfigs = nixosCfgs;
            };
          };

        nixosCfgs = builtins.mapAttrs mkNixos hosts;

        homeCfgs = builtins.listToAttrs (
          lib.mapAttrsToList (name: hostAttrs: {
            name = "adam@${name}";
            value = mkHm name hostAttrs;
          }) hosts
        );

        droidCfgs = {
          default = inputs.nix-on-droid.lib.nixOnDroidConfiguration {
            pkgs = import inputs.nixpkgs {
              system = "aarch64-linux";
              overlays = [ inputs.nix-on-droid.overlays.default ];
            };
            modules = [ ./hosts/droid/default.nix ];
          };
        };

      in
      {
        systems = [
          "x86_64-linux"
          "aarch64-linux"
        ];

        flake.nixosConfigurations = nixosCfgs;
        flake.homeConfigurations = homeCfgs;
        flake.nixOnDroidConfigurations = droidCfgs;

        perSystem =
          { system, ... }:
          let
            pkgs = import inputs.nixpkgs {
              inherit system overlays;
              config.allowUnfree = true;
            };
            updatable = lib.filterAttrs (_: drv: drv ? updateScript) pkgs.custom;
          in
          {
            packages =
              pkgs.custom
              // lib.optionalAttrs (system == "x86_64-linux") {
                ociImage = nixosCfgs."nixos-oci".config.system.build.image;
              };

            apps.update = {
              type = "app";
              program = lib.getExe (
                pkgs.writeShellApplication {
                  name = "update-packages";
                  runtimeInputs = [ pkgs.nix-update ];
                  text = ''
                    tmpfile=$(mktemp --suffix=.nix)
                    trap 'rm -f "$tmpfile"' EXIT
                    cat > "$tmpfile" <<EOF
                    { ... }:
                    let
                      pkgs = import ${inputs.nixpkgs} {
                        system = "${system}";
                        config.allowUnfree = true;
                      };
                      srcDir = $PWD/src;
                    in
                    pkgs.lib.mapAttrs' (
                      name: type:
                      let
                        pkgName = if type == "directory" then name else pkgs.lib.removeSuffix ".nix" name;
                      in
                      pkgs.lib.nameValuePair pkgName (pkgs.callPackage (srcDir + "/\''${name}") { })
                    ) (builtins.readDir srcDir)
                    EOF

                    targets=("$@")
                    if [ ''${#targets[@]} -eq 0 ]; then
                      targets=(${lib.escapeShellArgs (builtins.attrNames updatable)})
                    fi

                    for pkg in "''${targets[@]}"; do
                      echo "==> Updating $pkg"
                      extra_args=()
                      case "$pkg" in
                        ${lib.concatStringsSep "\n" (
                          lib.mapAttrsToList (
                            name: drv:
                            "${lib.escapeShellArg name}) extra_args=(${lib.escapeShellArgs (drv.updateArgs or [ ])}) ;;"
                          ) updatable
                        )}
                      esac
                      nix-update --file "$tmpfile" "''${extra_args[@]}" "$pkg"
                    done
                  '';
                }
              );
            };
          };
      }
    );
}
