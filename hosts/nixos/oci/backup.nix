# Host-specific facts for the Minecraft restic backup; the job itself lives in
# `modules/custom/minecraft`, which derives the paths from the declared servers.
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

    # `nofail` disk; the module guards the backup with a mount point condition.
    repository = "/mnt/backup/minecraft-restic";
    mountPoint = "/mnt/backup";
  };
}
