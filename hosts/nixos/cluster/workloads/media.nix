# Jellyfin media server workload with Intel QSV hardware transcoding.
{ pkgs, ... }:
{
  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      intel-media-driver
      intel-vaapi-driver
      libvdpau-va-gl
    ];
  };

  environment.sessionVariables = {
    LIBVA_DRIVER_NAME = "iHD";
  };

  # Pin jellyfin GID to match `arr` workload for shared /media idmapped mount access.
  users = {
    groups.jellyfin.gid = 980;
    users = {
      jellyfin.extraGroups = [
        "render"
        "video"
      ];
      adam.extraGroups = [ "jellyfin" ];
    };
  };

  services.jellyfin = {
    enable = true;
    openFirewall = true;

    hardwareAcceleration = {
      enable = true;
      type = "qsv";
      device = "/dev/dri/renderD128";
    };

    forceEncodingConfig = true;

    transcoding = {
      enableToneMapping = true;
      enableHardwareEncoding = true;

      hardwareDecodingCodecs = {
        h264 = true;
        hevc = true;
        hevc10bit = true;
        vp9 = true;
        av1 = true;
      };

      hardwareEncodingCodecs = {
        hevc = true;
        av1 = false;
      };
    };
  };
}
