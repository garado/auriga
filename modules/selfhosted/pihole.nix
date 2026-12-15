# █▀█ █ █░█ █▀█ █░░ █▀▀
# █▀▀ █ █▀█ █▄█ █▄▄ ██▄

# Network-wide DNS ad/tracker blocking

{
  flake.modules.nixos.pihole =
    { lib, config, ... }:
    let
      cfg = config.services.piholeDns;
    in
    {
      options.services.piholeDns = {
        enable = lib.mkEnableOption "Pi-hole DNS server";

        interface = lib.mkOption {
          type = lib.types.str;
          description = ''
            LAN interface to answer DNS queries on
          '';
          example = "wlp2s0";
        };

        webPort = lib.mkOption {
          type = lib.types.port;
          default = 8082;
          description = ''
            Port for the admin dashboard
          '';
        };

        upstreams = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "1.1.1.1"
            "1.0.0.1"
          ];
          description = "Upstream resolvers to forward non-blocked queries to";
        };

        lists = lib.mkOption {
          type = lib.types.listOf lib.types.attrs;
          default = [
            {
              url = "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts";
              description = "Steven Black's unified adlist";
            }
          ];
          description = ''
            Blocklists to load. Fetched by Pi-hole at runtime, so they stay current without a rebuild
          '';
        };

        serveTailnet = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Also answer DNS on tailscale0. Lets roaming devices (laptops,
            phones) use this resolver from anywhere, instead of only at home.
          '';
        };

        logRetentionDays = lib.mkOption {
          type = lib.types.int;
          default = 30;
          description = "Days of query log to keep before pruning.";
        };
      };

      config = lib.mkIf cfg.enable {
        services.pihole-ftl = {
          enable = true;
          inherit (cfg) lists;

          queryLogDeleter = {
            enable = true;
            age = cfg.logRetentionDays;
          };

          settings.dns = {
            inherit (cfg) interface upstreams;

            # bind only cfg.interface, leaving 127.0.0.53 to systemd-resolved
            listeningMode = "BIND";

            # don't forward bare hostnames or reverse lookups for private
            # ranges upstream (keeps LAN names off the internet)
            domainNeeded = true;
            bogusPriv = true;
          };

          # dns.interface takes a single interface, but dnsmasq accepts
          # repeated interface= lines, and BIND mode means bind-interfaces --
          # so this adds tailscale0 alongside cfg.interface.
          settings.misc.dnsmasq_lines = lib.mkIf cfg.serveTailnet [ "interface=tailscale0" ];
        };

        services.pihole-web = {
          enable = true;
          ports = [ cfg.webPort ];
        };

        # DNS to LAN clients; dashboard to LAN + tailnet
        networking.firewall.interfaces.${cfg.interface} = {
          allowedTCPPorts = [
            53
            cfg.webPort
          ];
          allowedUDPPorts = [ 53 ];
        };

        networking.firewall.interfaces."tailscale0" = {
          allowedTCPPorts = [ cfg.webPort ] ++ lib.optional cfg.serveTailnet 53;
          allowedUDPPorts = lib.optional cfg.serveTailnet 53;
        };
      };
    };
}
