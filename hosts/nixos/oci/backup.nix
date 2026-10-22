# The restic repository password for the Minecraft server backups.
#
# The backup job itself lives in `modules/custom/minecraft`, which derives the
# paths and the world flush from the declared servers. This file only carries
# the host-specific facts: the secret, where the repository lives, and the
# disk it lives on.
{
  inputs,
  ...
}:
{
  sops.secrets."restic-password" = {
    sopsFile = "${inputs.self}/secrets/serv.yaml";
    mode = "400";
  };

  nixosModules.minecraft.backup = {
    enable = true;

    # On the disk below, which is mounted `nofail` - the module guards the
    # backup with a mount point condition so an unmounted disk cannot be
    # initialized as an empty repository on the root filesystem.
    repository = "/mnt/backup/minecraft-restic";
    mountPoint = "/mnt/backup";
  };
}
