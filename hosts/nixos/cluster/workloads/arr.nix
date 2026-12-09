# Media acquisition stack (qBittorrent + Sonarr + Radarr + Bazarr).
{
  # Pin jellyfin GID to match `media` workload for shared /media idmapped mount access.
  users = {
    groups.jellyfin.gid = 980;
    users = {
      sonarr.extraGroups = [ "jellyfin" ];
      radarr.extraGroups = [ "jellyfin" ];
      bazarr.extraGroups = [ "jellyfin" ];
      adam.extraGroups = [ "jellyfin" ];
    };
  };

  services = {
    qbittorrent = {
      enable = true;
      webuiPort = 8181;
      openFirewall = true;
    };

    sonarr = {
      enable = true;
      openFirewall = true;
    };

    radarr = {
      enable = true;
      openFirewall = true;
    };

    bazarr = {
      enable = true;
      openFirewall = true;
    };
  };
}
