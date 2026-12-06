# █░█ █▀▀ █░░ █░░ █▀▀ █▄░█ █▀▀
# █▀█ ██▄ █▄▄ █▄▄ ██▄ █░▀█ ██▄

# Raspberry Pi 4B running nightly offsite backups.
# See https://github.com/nvmd/nixos-raspberrypi

{ config, inputs, ... }:
{
  flake.nixosConfigurations.hellene = inputs.nixos-raspberrypi.lib.nixosSystem {
    modules = [
      (inputs.nixos-raspberrypi.nixosModules.raspberry-pi-4.base)
      (inputs.nixos-raspberrypi.nixosModules.sd-image)
    ]
    ++ (with config.flake.modules.nixos; [
      claude
      cli-tools
      git
      home-manager
      mdns
      mosh
      nix-settings
      sops
      sshd
      tailscale
      unfree
      zsh
    ])
    ++ [
      (
        { lib, ... }:
        {
          networking.hostName = "hellene";

          home-manager.users.alexis = {
            imports = with config.flake.modules.homeManager; [
              claude
              git
              lf
              nvim
              tmux
              zsh
            ];

            home.stateVersion = "26.05";
            programs.home-manager.enable = true;
          };

          sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
          services.tailscale.useRoutingFeatures = "client";

          users.users.alexis = {
            isNormalUser = true;
            extraGroups = [ "wheel" ];
            initialPassword = "changeme"; # TODO swap for hashedPasswordFile (sops secret)
            openssh.authorizedKeys.keys = [
              "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAID/4n/byj0IRfnq190h8lUK7CA6clNehtLHMw0jNhZGJ alexis@astarion"
            ];
          };

          system.stateVersion = "26.05";
        }
      )
    ];
  };
}
