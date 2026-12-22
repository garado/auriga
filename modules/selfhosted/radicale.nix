# █▀█ ▄▀█ █▀▄ █ █▀▀ ▄▀█ █░░ █▀▀
# █▀▄ █▀█ █▄▀ █ █▄▄ █▀█ █▄▄ ██▄

# CalDAV/CardDAV server

{
  flake.modules.nixos.radicale =
    { config, ... }:
    {
      sops.secrets."radicale/htpasswd" = {
        owner = "radicale";
        restartUnits = [ "radicale.service" ];
      };

      services.radicale = {
        enable = true;
        settings = {
          server.hosts = [ "0.0.0.0:5232" ]; # needed for tailscale/tsdproxy access
          auth = {
            type = "htpasswd";
            htpasswd_filename = config.sops.secrets."radicale/htpasswd".path;
            htpasswd_encryption = "bcrypt";
          };
          storage.filesystem_folder = "/var/lib/radicale/collections";
        };
      };

      networking.firewall.interfaces."podman+".allowedTCPPorts = [ 5232 ];
    };
}
