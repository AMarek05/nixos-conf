# Roleplay workload: SillyTavern (with static asset cache headers) + local image-proxy.
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  sillytavernWithCache = pkgs.sillytavern.overrideAttrs (old: {
    postInstall = (old.postInstall or "") + ''
      mkdir -p $out/lib/node_modules/sillytavern/public/scripts/extensions/third-party
      sed -i "s|app.use(express.static(path.join(serverDirectory, 'public'), {}));|app.use(express.static(path.join(serverDirectory, 'public'), { maxAge: '7d', etag: true }));|" \
        $out/lib/node_modules/sillytavern/src/server-main.js
    '';
  });
in
{
  imports = [
    lib.my.modules.image-proxy
  ];

  networking.firewall.allowedTCPPorts = [ 8000 ];

  sops.age.keyFile = "/var/lib/sops-nix/key.age";

  services.sillytavern = {
    enable = true;
    package = sillytavernWithCache;
    configFile = "/var/lib/SillyTavern/config.yaml.bak";
    port = 8000;
    listen = true;
    whitelist = false;
  };

  services.image-proxy = {
    enable = true;
    port = 8765;
    sopsFile = inputs.self + "/secrets/rp.yaml";
    upstream.envFile = config.sops.templates."image-proxy-env".path;
  };

  users.users.adam.extraGroups = [ "sillytavern" ];
}
