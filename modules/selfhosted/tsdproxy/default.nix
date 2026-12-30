# ▀█▀ █▀ █▀▄ █▀█ █▀█ █▀█ ▀▄▀ █▄█
# ░█░ ▄█ █▄▀ █▀▀ █▀▄ █▄█ █░█ ░█░

# tsdproxy is a tool used to assign distinct subdomains to services on a tailnet.

{
  flake.modules.nixos.tsdproxy =
    { config, ... }:
    {
      imports = [ ./_docker-compose.nix ];

      networking.firewall.interfaces."tailscale0".allowedTCPPorts = [ 8080 ];

      systemd.services."podman-tsdproxy-tsdproxy" = {
        after = [ "podman.socket" ];
        requires = [ "podman.socket" ];
        restartTriggers = [ ./proxies.yaml ];
      };

      # create docker-compatible socket so tsdproxy can talk to podman as if it were docker
      virtualisation.podman.dockerSocket.enable = true;

      # tsdproxy can't read secrets from a file, so template the whole config
      sops.secrets."tailscale/tsdproxy/clientId".owner = "root";
      sops.secrets."tailscale/tsdproxy/clientSecret".owner = "root";
      sops.templates."tsdproxy.yaml" = {
        restartUnits = [ "podman-tsdproxy-tsdproxy.service" ];
        content = ''
          defaultProxyProvider: default
          docker:
            local: # name of the docker target provider
              host: unix:///var/run/docker.sock # host of the docker socket or daemon
              targetHostname: 10.0.0.95 # hostname or IP of docker server
              defaultProxyProvider: default # name of which proxy provider to use
          lists:
            services:
              filename: /config/proxies.yaml
              defaultProxyProvider: default
          tailscale:
            providers:
              default: # name of the provider
                clientId: "${config.sops.placeholder."tailscale/tsdproxy/clientId"}"
                clientSecret: "${config.sops.placeholder."tailscale/tsdproxy/clientSecret"}"
                tags: "tag:tsdproxy"
                controlUrl: https://controlplane.tailscale.com
            dataDir: /data/
          http:
            hostname: 0.0.0.0
            port: 8080
          log:
            level: info # set logging level info, error or trace
            json: false # set to true to enable json logging
          proxyAccessLog: true # set to true to enable container access log
        '';
      };

      environment.etc."tsdproxy/proxies.yaml".source = ./proxies.yaml;
    };
}
