# Forgejo Actions CI runner workload (QEMU microVM with writable /nix/store overlay and native Nix sandboxing).
{
  config,
  inputs,
  pkgs,
  ...
}:
let
  sshKeys = import ../common/ssh-keys.nix;
in
{
  imports = [
    ../common/nix-builder.nix
  ];

  users.groups.runner.gid = 971;
  users.users.runner = {
    uid = 971;
    group = "runner";
    isSystemUser = true;
    shell = pkgs.bash;
    home = "/var/lib/runner";
    openssh.authorizedKeys.keys = sshKeys;
  };

  sops.secrets."runner-token" = {
    sopsFile = inputs.self + "/secrets/runner.yaml";
    owner = "root";
    mode = "0400";
  };

  # Native Nix build sandboxing works out of the box inside the QEMU microVM.
  nix.settings = {
    sandbox = true;
    narinfo-cache-negative-ttl = 0;
    trusted-users = [
      "runner"
    ];
  };

  services.forgejo-runner = {
    instances."native" = {
      enable = true;

      settings = {
        server.connections.default = {
          url = "https://git.amarek.pl";
          uuid = "5012e7fb-5114-417e-ad1e-e8994a08047a";
        };
        runner.labels = [
          "nixos:host"
        ];
      };

      secrets.server.connections.default.token_url = config.sops.secrets."runner-token".path;

      hostPackages = with pkgs; [
        coreutils
        curl
        wget
        bash
        gitMinimal
        nh
        attic-client
        gawk
        gnused
        nodejs
        lix
        cargo
        gcc
        clang
      ];
    };
  };
}
