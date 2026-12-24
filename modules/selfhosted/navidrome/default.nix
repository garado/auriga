# █▄░█ ▄▀█ █░█ █ █▀▄ █▀█ █▀█ █▀▄▀█ █▀▀
# █░▀█ █▀█ ▀▄▀ █ █▄▀ █▀▄ █▄█ █░▀░█ ██▄

# Music streaming server
#
# Usage:
#   services.navidromeServer = {
#     enable = true;
#     musicFolder = "/srv/vault/Music";
#   };

{
  flake.modules.nixos.navidrome =
    { lib, config, ... }:
    let
      cfg = config.services.navidromeServer;
    in
    {
      options.services.navidromeServer = {
        enable = lib.mkEnableOption "Navidrome music server";

        musicFolder = lib.mkOption {
          type = lib.types.str;
          description = "Path to the music library Navidrome should serve.";
          example = "/srv/vault/Music";
        };
      };

      config = lib.mkIf cfg.enable {
        nixpkgs.overlays = [
          (final: prev: {
            # Subsonic API only allows ratings from 1-5; patch it to 0-100
            navidrome-unwrapped = prev.navidrome-unwrapped.overrideAttrs (old: {
              patches = (old.patches or [ ]) ++ [
                ./navidrome-100-rating.patch
                ./navidrome-100-rating-api.patch
              ];
            });
          })
        ];

        services.navidrome = {
          enable = true;
          settings = {
            MusicFolder = cfg.musicFolder;
            Address = "0.0.0.0"; # needed for tailscale/tsdproxy access
          };
        };

        sops.secrets."lastfm/key" = { };
        sops.secrets."lastfm/secret" = { };

        sops.templates."navidrome-lastfm-env".content = ''
          ND_LASTFM_ENABLED=true
          ND_LASTFM_APIKEY=${config.sops.placeholder."lastfm/key"}
          ND_LASTFM_SECRET=${config.sops.placeholder."lastfm/secret"}
        '';

        systemd.services.navidrome.serviceConfig.EnvironmentFile =
          config.sops.templates."navidrome-lastfm-env".path;

        networking.firewall.interfaces."podman+" = {
          allowedTCPPorts = [ 4533 ];
        };
      };
    };
}
