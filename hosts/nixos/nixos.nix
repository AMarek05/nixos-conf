{
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ./default.nix
    ./hardware/nixos-hardware.nix
    ./hardware/gpu/nvidia.nix

    inputs.aagl.nixosModules.default

    lib.my.modules.koboldcpp
  ];

  services.koboldcpp = {
    enable = true;
    # Keep RTX 5080 VRAM free for gaming; start on demand with `systemctl start koboldcpp`.
    autoStart = false;

    host = "0.0.0.0";
    port = 5001;
    openTailscaleFirewall = true;

    contextSize = 16384;
    quantKv = 1; # q8_0 KV cache
    useSwa = true;
    jinja = true;

    model = {
      repo = "HauhauCS/Gemma4-26B-A4B-Uncensored-HauhauCS-Balanced";
      file = "Gemma4-26B-A4B-Uncensored-HauhauCS-Balanced-IQ4_XS.gguf";
      sha256 = "61b277f4dde555fc6c04c9024a9580ef8c83f2f19504f3989a15f95684257426";
    };
  };

  nixosModules.security.sandbox.enable = true;
  nixosModules.security.tpm2.enable = true;

  nixosModules.vpn.tailscale.enable = true;
  nixosModules.gaming.enable = true;

  programs.sleepy-launcher.enable = true;

  programs.kdeconnect.enable = true;

  networking.hostName = lib.mkForce "nixos";

  # No battery on desktop
  services.upower.enable = lib.mkForce false;

  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

  boot.loader.grub = {
    enable = true;
    device = "nodev";
    efiSupport = true;
    efiInstallAsRemovable = false;
    default = "saved";
    gfxmodeEfi = "1920x1080";
    splashImage = null;
    theme = pkgs.sleek-grub-theme.override {
      withStyle = "dark";
      withBanner = "Hello, Adam";
    };

    useOSProber = false;
    extraEntriesBeforeNixOS = true;

    extraPerEntryConfig = ''
      clear
    '';

    extraConfig = ''
      insmod keystatus
      if keystatus --shift; then
        set timeout=-1
        set timeout_style=menu
      else
        set timeout=0
        set timeout_style=hidden
      fi
    '';

    extraInstallCommands = ''
      ${pkgs.coreutils}/bin/cat <<'EOF' >> /boot/grub/grub.cfg
      menuentry "UEFI Firmware Settings" --class efi {
        fwsetup
      }
      EOF
    '';
  };

  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.timeout = 0;

  services.udisks2.enable = true;
  services.gvfs.enable = true;
  services.tumbler.enable = true;

  services.btrfs.autoScrub = {
    enable = true;
    interval = "monthly";
    fileSystems = [
      "/"
      "/mnt/Fast"
      "/mnt/Hard"
    ];
  };

  boot.kernelPackages = pkgs.linuxPackages_zen;
  system.stateVersion = "25.05";
}
