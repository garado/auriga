# █▀█ █▀▀ █▄░█ ▄▀█ █ █▀ █▀ ▄▀█ █▄░█ █▀▀ █▀▀
# █▀▄ ██▄ █░▀█ █▀█ █ ▄█ ▄█ █▀█ █░▀█ █▄▄ ██▄

{ inputs, ... }:
{
  flake.modules.nixos.renaissance =
    { ... }:
    {
      imports = [ inputs.renaissance.nixosModules.default ];

      services.renaissance = {
        enable = true;
        host = "0.0.0.0"; # for tailscale/tsdproxy access
        port = 4000;
        timezone = "America/Los_Angeles";
      };

      networking.firewall.interfaces."podman+".allowedTCPPorts = [ 4000 ];
    };
}
