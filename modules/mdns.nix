# █▀▄▀█ █▀▄ █▄░█ █▀
# █░▀░█ █▄▀ █░▀█ ▄█

# Local network hostname resolution + service discovery.
# This lets you talk to a device over LAN, e.g. `ping gethsemane.local` or `ssh user@gethsemane.local`.

{
  flake.modules.nixos.mdns = {
    services.resolved.enable = true;
    networking.networkmanager.dns = "systemd-resolved";
    networking.firewall.allowedUDPPorts = [ 5353 ];

    services.avahi = {
      enable = true;
      nssmdns4 = true;
      settings.publish = {
        "disable-publishing" = false;
        "publish-addresses" = true;
        "publish-workstation" = true;
      };
    };
  };
}
