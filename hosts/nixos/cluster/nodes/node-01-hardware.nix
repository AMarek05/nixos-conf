# Placeholder hardware configuration for node-01.
# Regenerate via `nixos-generate-config --show-hardware-config` on the Proxmox
# staging VM first, and again on the bare-metal server before cutover.
{
  lib,
  modulesPath,
  ...
}:
{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  boot.initrd.availableKernelModules = [
    "nvme"
    "xhci_pci"
    "ahci"
    "usbhid"
    "usb_storage"
    "sd_mod"
    "virtio_pci"
    "virtio_scsi"
  ];
  boot.kernelModules = [ "kvm-intel" ];

  # Replace with bare-metal Btrfs subvolumes (@, @nix, @hypervisor, @var-log) or ext4 UUIDs.
  fileSystems."/" = {
    device = lib.mkDefault "/dev/disk/by-label/nixos-root";
    fsType = lib.mkDefault "btrfs";
    options = lib.mkDefault [
      "subvol=@"
      "compress=zstd"
      "noatime"
    ];
  };

  fileSystems."/boot" = {
    device = lib.mkDefault "/dev/disk/by-label/ESP";
    fsType = lib.mkDefault "vfat";
    options = [
      "fmask=0077"
      "dmask=0077"
    ];
  };

  hardware.cpu.intel.updateMicrocode = lib.mkDefault true;
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
}
