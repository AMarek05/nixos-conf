{
  lib,
  config,
  osConfig,
  osConfigs,
  clusterMeta ? null,
  ...
}:
let
  inherit (lib)
    mkEnableOption
    mkIf
    mkMerge
    mapAttrs
    optionalAttrs
    ;

  useCluster = config.hmModules.user.ssh.useClusterHosts;
  serverConfig = osConfigs."nixos-server".config;
  isServer = osConfig.networking.hostName == "nixos-server";

  clusterSsh = if clusterMeta != null then clusterMeta.sshHosts else { };
  # Expose hypervisor nodes immediately during staging coexistence without colliding with live Proxmox hosts.
  clusterNodeSsh = lib.filterAttrs (name: _: lib.hasPrefix "node-" name) clusterSsh;
in
{
  options.hmModules.user.ssh.useClusterHosts =
    mkEnableOption "switch SSH hosts from legacy Proxmox/nixos-server to nix-hypervisor clusterMeta.sshHosts";

  config = mkIf (lib.my.isEnabled config "hmModules" "user.ssh") {
    home.activation.ensureSshSockets = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      mkdir -p $HOME/.ssh/sockets
      chmod 700 $HOME/.ssh/sockets
    '';

    programs.ssh = {
      enable = true;

      enableDefaultConfig = false;

      settings = mkMerge [
        {
          "*" = {
            ControlMaster = "auto";
            ControlPath = "~/.ssh/sockets/%r@%h:%p";
            ControlPersist = "15m";
          };

          "nixos-oci" = {
            HostName = "amarek.pl";
            User = "adam";
            Port = 2222;
            ForwardAgent = true;
          };

          "polluks" = {
            HostName = "polluks.cs.put.poznan.pl";
            User = "inf164182";
          };
        }

        (optionalAttrs useCluster clusterSsh)

        (optionalAttrs (!useCluster) (
          {
            "admin" = {
              HostName = "admin";
              User = "root";
            };

            "proxmox" = {
              HostName = "proxmox";
              User = "root";

              ProxyJump = "admin";
            };

            "nixos-server" = {
              HostName = "nixos-server";
              User = "adam";

              ProxyJump = "admin";
              ForwardAgent = true;
            };
          }
          // clusterNodeSsh
          // (mapAttrs (containerName: containerData: {
            HostName = containerData.localAddress;
            User = containerName;

            ProxyJump = lib.mkIf (!isServer) "nixos-server";
          }) serverConfig.containers)
        ))
      ];
    };
  };
}
