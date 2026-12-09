{
  description = "My NixOS Flake Configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:NixOS/nixpkgs/nixos-26.11";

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
      url = "git+https://git.amarek.pl/amarek-inc/forge.git?ref=refs/tags/v2.1.0";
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

    nix-hypervisor = {
      url = "git+https://git.amarek.pl/amarek-inc/nix-hypervisor.git";
      inputs.nixpkgs.follows = "nixpkgs";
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
              my =
                let
                  libDir = ./lib;
                  libEntries = final.mapAttrs' (
                    name: type:
                    let
                      fnName = if type == "directory" then name else final.removeSuffix ".nix" name;
                      path = libDir + "/${name}";
                    in
                    final.nameValuePair fnName (import path { lib = final; })
                  ) (builtins.readDir libDir);
                in
                libEntries
                // {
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
            custom = import ./default.nix { pkgs = final; };
          })
        ];

        commonImports = [
          inputs.sops-nix.nixosModules.sops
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

        cluster = inputs.nix-hypervisor.lib.mkCluster {
          inherit inputs overlays lib;
          pkgsConfig.allowUnfree = true;
          sharedHostModules = [
            inputs.sops-nix.nixosModules.sops
          ];
          sharedGuestModules = [
            inputs.sops-nix.nixosModules.sops
            ./hosts/nixos/cluster/common/guest-base.nix
          ];
          clusterConfig = import ./hosts/nixos/cluster/default.nix;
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
              osConfig = allNixosCfgs.${name}.config;

              osConfigs = allNixosCfgs;
              clusterMeta = cluster.meta;
            };
          };

        nixosCfgs = builtins.mapAttrs mkNixos hosts;
        allNixosCfgs = nixosCfgs // cluster.nixosConfigurations;

        clusterHmHosts = lib.mapAttrs (_: n: {
          nixpkgs = inputs.nixpkgs;
          inherit (n) system;
        }) cluster.meta.nodes;

        homeCfgs = builtins.listToAttrs (
          lib.mapAttrsToList (name: hostAttrs: {
            name = "adam@${name}";
            value = mkHm name hostAttrs;
          }) (hosts // clusterHmHosts)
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

        flake.nixosConfigurations = allNixosCfgs;
        flake.homeConfigurations = homeCfgs;
        flake.nixOnDroidConfigurations = droidCfgs;
        flake.deploy = cluster.deploy;

        perSystem =
          { system, ... }:
          let
            pkgs = import inputs.nixpkgs {
              inherit system overlays;
              config.allowUnfree = true;
            };
            # Runs each package's own passthru.updateScript using the same
            # protocol as nixpkgs' maintainers/scripts/update.nix (UPDATE_NIX_*
            # env vars). nix-update reads UPDATE_NIX_ATTR_PATH and evaluates
            # ./default.nix, so the scripts run from the repo root.
            updatable = lib.filterAttrs (_: p: p ? updateScript) pkgs.custom;

            updateCase =
              name: p:
              let
                s = p.updateScript;
                # updateScript may be a list, a path/derivation, or { command = ...; }
                cmd = map (x: "${x}") (lib.toList (if builtins.isAttrs s && s ? command then s.command else s));
              in
              ''
                ${lib.escapeShellArg name})
                  UPDATE_NIX_ATTR_PATH=${lib.escapeShellArg name} \
                  UPDATE_NIX_PNAME=${lib.escapeShellArg (p.pname or name)} \
                  UPDATE_NIX_OLD_VERSION=${lib.escapeShellArg (p.version or "")} \
                    ${lib.escapeShellArgs cmd} ;;
              '';
          in
          {
            checks = cluster.checks.${system} or { };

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
                  runtimeInputs = [ pkgs.git ];
                  text = ''
                    cd "$(git rev-parse --show-toplevel)"

                    if [ $# -eq 0 ]; then
                      set -- ${lib.escapeShellArgs (builtins.attrNames updatable)}
                    fi

                    failed=()
                    for pkg in "$@"; do
                      echo "==> $pkg"
                      case "$pkg" in
                        ${lib.concatStrings (lib.mapAttrsToList updateCase updatable)}
                        *) echo "no updateScript for '$pkg'" >&2; false ;;
                      esac || failed+=("$pkg")
                    done

                    if [ ''${#failed[@]} -gt 0 ]; then
                      echo "failed: ''${failed[*]}" >&2
                      exit 1
                    fi
                  '';
                }
              );
            };
          };
      }
    );
}
