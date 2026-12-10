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
        { lib, pkgs, ... }:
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

          programs.zsh.shellAliases.rebuild = lib.mkForce "sudo nixos-rebuild switch --flake .#$(hostname) --accept-flake-config";

          sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
          services.tailscale.useRoutingFeatures = "client";

          fileSystems."/mnt/hyperion" = {
            device = "/dev/disk/by-uuid/23726704-bf3d-4b60-8886-ba476d1abb71";
            fsType = "ext4";
            options = [ "nofail" ];
          };

          # The HDD (0bc2:2037) borks under sustained write when driven via UAS.
          # This forces it to use usb-storage instead.
          boot.kernelParams = [ "usb-storage.quirks=0bc2:2037:u" ];

          users.users.alexis = {
            isNormalUser = true;
            extraGroups = [ "wheel" ];
            openssh.authorizedKeys.keys = [
              "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAID/4n/byj0IRfnq190h8lUK7CA6clNehtLHMw0jNhZGJ alexis@astarion"
            ];
          };

          users.groups.restic-backup = { };
          users.users.restic-backup = {
            isSystemUser = true;
            group = "restic-backup";
            shell = "${pkgs.shadow}/bin/nologin";
            openssh.authorizedKeys.keys = [
              "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMGMZo6vG+hKCP8og4+zTMbkApAu8MOpwWJW7o55dvwQ root@gethsemane"
            ];
          };

          # make restic-backup user only able to access /mnt/hyperion/
          services.openssh.extraConfig = ''
            Match User restic-backup
              ChrootDirectory /mnt/hyperion
              ForceCommand internal-sftp
              PermitTTY no
              AllowTcpForwarding no
              X11Forwarding no
          '';

          system.stateVersion = "26.05";
        }
      )
    ];
  };
}
