# █ █▀▄▀█ █▀▄▀█ █ █▀▀ █░█
# █ █░▀░█ █░▀░█ █ █▄▄ █▀█

# Google Photos alternative. Native NixOS service, not docker-compose.

{
  flake.modules.nixos.immich = {
    # skip flaky test
    nixpkgs.overlays = [
      (final: prev: {
        valkey = prev.valkey.overrideAttrs (_: {
          doCheck = false;
        });

        # fix issue with upstream packaging
        pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
          (pyfinal: pyprev: {
            openexr = pyprev.openexr.overrideAttrs (_: {
              postPatch = ''
                substituteInPlace pyproject.toml \
                  --replace-fail '"scikit-build-core==1.1.1", "pybind11==3.1.0", "build==1.6.1"' \
                                 '"scikit-build-core", "pybind11", "build"'
              '';
            });
          })
        ];
      })
    ];

    # TODO Removed after upgrading to 26.11
    nixpkgs.config.permittedInsecurePackages = [
      "immich-2.7.5"
    ];

    services.immich = {
      enable = true;
      mediaLocation = "/var/lib/immich";
      host = "0.0.0.0"; # needed for tailscale access
    };

    networking.firewall.interfaces."tailscale0".allowedTCPPorts = [ 2283 ];
    networking.firewall.interfaces."podman+".allowedTCPPorts = [ 2283 ];
  };
}
