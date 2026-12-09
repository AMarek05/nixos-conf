# Vaultwarden workload with dedicated local PostgreSQL.
{
  networking.firewall.allowedTCPPorts = [ 8222 ];

  services.vaultwarden = {
    enable = true;
    dbBackend = "postgresql";
    configurePostgres = true;

    config = {
      ROCKET_ADDRESS = "0.0.0.0";
      ROCKET_PORT = 8222;
    };
  };
}
