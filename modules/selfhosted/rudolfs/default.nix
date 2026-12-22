# █▀█ █░█ █▀▄ █▀█ █░░ █▀▀ █▀
# █▀▄ █▄█ █▄▀ █▄█ █▄▄ █▀░ ▄█

# Self-hosted Git LFS server

{
  flake.modules.nixos.rudolfs =
    { ... }:
    {
      imports = [ ./_docker-compose.nix ];

      # rudolfs is published on host port 8090; tsdproxy proxies to 10.0.0.95:8090
      # (tsdproxy/proxies.yaml), so let its container through
      networking.firewall.interfaces."podman+".allowedTCPPorts = [ 8090 ];

      systemd.tmpfiles.rules = [
        "d /var/lib/rudolfs/cache 0755 root root -"
        "d /var/lib/rudolfs/storage 0755 root root -"
      ];
    };
}
