# Minimal shared guest profile applied to every LXC and QEMU cluster workload.
{
  lib,
  pkgs,
  workload,
  ...
}:
let
  sshKeys = import ./ssh-keys.nix;
in
{
  time.timeZone = lib.mkDefault "Europe/Warsaw";

  environment.systemPackages = [ pkgs.ghostty.terminfo ];

  systemd.settings.Manager.DefaultTimeoutStopSec = "5s";

  services.openssh = {
    enable = lib.mkDefault true;
    openFirewall = lib.mkDefault true;
    settings = {
      PasswordAuthentication = lib.mkDefault false;
      KbdInteractiveAuthentication = lib.mkDefault false;
      PermitRootLogin = lib.mkDefault "no";
    };
    # Persist SSH host keys on /var for QEMU microVMs whose rootfs is ephemeral tmpfs.
    hostKeys = lib.mkIf (workload.engine == "qemu") (
      lib.mkDefault [
        {
          path = "/var/lib/ssh/ssh_host_ed25519_key";
          type = "ed25519";
        }
      ]
    );
  };

  users.groups.adam = { };
  users.users.adam = {
    isNormalUser = true;
    group = "adam";
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = sshKeys;
  };

  system.stateVersion = lib.mkDefault "25.11";
}
