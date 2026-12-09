# Shared Nix + SOPS profile for builder/agent guests (runner, agy, hermes).
# Uses the per-guest native age key staged at /var/lib/sops-nix/key.age.
{
  config,
  inputs,
  lib,
  pkgs,
  workload,
  ...
}:
let
  sharedSecrets = inputs.self + "/secrets/nix-shared.yaml";

  nixpkgsUnfree =
    let
      np = inputs.nixpkgs;
      flakeNix = pkgs.writeText "flake.nix" ''
        {
          inputs.nixpkgs.url = "path:${np}";
          outputs = { nixpkgs, ... }: {
            inherit (nixpkgs) lib nixosModules htmlDocs;
            legacyPackages = builtins.mapAttrs (
              system: _:
              import nixpkgs {
                inherit system;
                config.allowUnfree = true;
              }
            ) nixpkgs.legacyPackages;
          };
        }
      '';
      flakeLock = pkgs.writeText "flake.lock" (
        builtins.toJSON {
          nodes = {
            nixpkgs = {
              locked = {
                inherit (np) lastModified narHash;
                path = "${np}";
                type = "path";
              };
              original = {
                path = "${np}";
                type = "path";
              };
            };
            root.inputs.nixpkgs = "nixpkgs";
          };
          root = "root";
          version = 7;
        }
      );
    in
    pkgs.runCommand "nixpkgs-unfree" { } ''
      mkdir -p $out
      cp ${flakeNix} $out/flake.nix
      cp ${flakeLock} $out/flake.lock
    '';
in
{
  sops = {
    age.keyFile = lib.mkDefault "/var/lib/sops-nix/key.age";

    secrets = {
      "gh-token-nix" = {
        owner = "root";
        key = "gh-token";
        sopsFile = sharedSecrets;
      };

      "attic_client_key" = {
        owner = "root";
        sopsFile = sharedSecrets;
      };
    };

    templates = {
      "nix-access-token" = {
        owner = "root";
        content = ''
          access-tokens = github.com=${config.sops.placeholder."gh-token-nix"}
        '';
      };

      "nix-netrc" = {
        owner = "root";
        group = "wheel";
        mode = "0640";
        content = ''
          machine cache.amarek.pl
          login attic
          password ${config.sops.placeholder."attic_client_key"}
        '';
      };
    };
  };

  nix = {
    enable = lib.mkForce true;
    package = pkgs.lix;

    registry.unfree.to = {
      type = "path";
      path = "${nixpkgsUnfree}";
    };

    # Only run automatic GC on QEMU builder guests with a private writable /nix/.rw-store.
    gc = lib.mkIf (workload.engine == "qemu") {
      automatic = true;
      dates = [ "Sun *-*-* 04:00:00" ];
      randomizedDelaySec = "1h";
      persistent = true;
    };

    settings = {
      substituters = [
        "https://cache.nixos.org/"
        "https://nix-community.cachix.org"
        "https://hermes-agent.cachix.org"
        "https://hyprland.cachix.org"
        "https://ezkea.cachix.org"
        "https://cache.amarek.pl/nixos-cache"
        "https://mic92.cachix.org"
      ];

      trusted-public-keys = [
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        "hermes-agent.cachix.org-1:jN3pjR50Mxi4SESKC/FIMNM6/LCosvPk2VUwzVvebzU="
        "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc="
        "ezkea.cachix.org-1:ioBmUbJTZIKsHmWWXPe1FSFbeVe+afhfgqgTSNd34eI="
        "nixos-cache:Jp03HL/iNrPtKzxlNt1BoGlYVXv8NWpN/yoX1cd8ppc="
        "mic92.cachix.org-1:gi8IhgiT3CYZnJsaW7fxznzTkMUOn1RY4GmXdT/nXYQ="
      ];

      max-jobs = "auto";
      cores = 0;

      experimental-features = [
        "nix-command"
        "flakes"
      ];

      min-free = 5 * 1024 * 1024 * 1024;
      max-free = 20 * 1024 * 1024 * 1024;
    };

    extraOptions = ''
      netrc-file = ${config.sops.templates."nix-netrc".path}
      !include ${config.sops.templates."nix-access-token".path}
    '';
  };
}
