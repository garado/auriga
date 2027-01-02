# ▄▀█ █▀ ▀█▀ ▄▀█ █▀█ █ █▀█ █▄░█
# █▀█ ▄█ ░█░ █▀█ █▀▄ █ █▄█ █░▀█

# Framework 13. Daily driver.

{ config, inputs, ... }:
{
  flake.modules.nixos."hosts/astarion" =
    { pkgs, lib, ... }:
    {
      # modules ---------------------------------------------------------------------
      imports = [
        ./_hardware-configuration.nix
      ]
      ++ (with config.flake.modules.nixos; [
        audio
        bluetooth
        claude
        cli-tools
        editor
        fonts
        git
        graphical-session
        guitarix
        home-manager
        hugo
        hyprland
        iphone-connect
        laptop
        locale
        mdns
        networkmanager
        nfs-client
        nix-settings
        obsidian # TODO remove after migrating data out of obsidian
        sops
        steam
        syncthing
        tailscale
        thunar
        unfree
        zsh
      ]);

      home-manager.users.alexis = {
        imports = with config.flake.modules.homeManager; [
          beets
          blender
          cdrip
          claude
          firefox
          git
          gtk
          hyprland
          kitty
          labyrinthine
          ledger
          lf
          nvim
          obsidian
          picard
          zsh
        ];
      };
      # /modules --------------------------------------------------------------------

      home-manager.users.alexis = {
        home.stateVersion = "24.11";

        beets.libraryPath = "/mnt/vault/Music/Library";

        cdrip.stagingPath = "/mnt/vault/Music/Library/.abcde-staging";
        cdrip.libraryPath = "/mnt/vault/Music/Library";

        # let home-manager manage/upgrade itself
        programs.home-manager.enable = true;

        # reload systemd user services more gracefully on rebuild
        systemd.user.startServices = "sd-switch";

        programs.zsh.shellAliases = {
          tabs = "cd ~/Documents/Music/guitar/";
          edl = "cd $ENCHIRIDION/self/ledger ; nvim 2024/2024.ledger";
          todo = "cd ~/Documents/stickynotes/ ; nvim todo.md";
          py = "python3.11";
        };

        wayland.windowManager.hyprland.extraConfig = ''
          hl.monitor({
            output = "eDP-1",
            mode = "2256x1504@59.99900",
            position = "0x1080",
            scale = 1,
          })

          hl.on("hyprland.start", function()
            hl.exec_cmd("sleep 1 && awww-daemon &")
            hl.exec_cmd("labyrinthine &")
          end)
        '';

        services.gammastep = {
          enable = true;
          provider = "manual";
          latitude = 37.6500;
          longitude = -122.3200;
        };
      };

      # packages --------------------------------------------------------------------
      environment.systemPackages = with pkgs; [
        signal-desktop
        xournalpp
        spotdl

        framework-tool
        mpv
        feh
        gthumb
        imagemagick
        zathura
        gimp
        sox
        audacity
        ffmpeg
        shotcut
        obs-studio

        vim

        yt-dlp
        id3v2
        pkgs.python3Packages.mutagen

        lmms

        prismlauncher
      ];
      # /packages -------------------------------------------------------------------

      # secrets management
      sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
      services.tailscale.useRoutingFeatures = "client";
      sops.secrets."delve/gmail-app-pass" = {
        owner = "alexis";
      };
      sops.secrets."navidrome/url".owner = "alexis";
      sops.secrets."navidrome/user".owner = "alexis";
      sops.secrets."navidrome/pass".owner = "alexis";

      services.nfsMount = {
        enable = true;
        server = "gethsemane";
        remotePath = "/srv/vault";
      };

      boot.loader.systemd-boot.enable = true;
      boot.loader.efi.canTouchEfiVariables = true;

      # QEMU-emulate aarch64 to cross-build (used for hellene's initial sd-image)
      boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

      # avoid conflicting/duplicate AMD audio codec drivers
      boot.blacklistedKernelModules = [
        "snd_pci_ps"
        "snd_rn_pci_acp3x"
        "snd_pci_acp3x"
      ];

      # framework13 workarounds
      boot.kernelParams = [
        "amdgpu.abm_level=0" # disable adaptive backlight management (flicker)
        "amdgpu.dcdebugmask=0x10" # disable panel self refresh (flicker)
        "snd_hda_intel.dmic_detect=0" # fix internal mic/speaker misdetection
      ];

      # the NixOS release this machine was first set up with
      system.stateVersion = "24.11";

      services.auriga-syncthing = {
        enable = true;
        user = "alexis";
        musicPath = null;
        playlistPath = /home/alexis/Music/Playlists/cmus-playlist-defs/playlists;
        playlistMetaPath = /home/alexis/.config/labyrinthine/playlists;
        ledgerPath = /home/alexis/Documents/ledger/data;
      };

      # TODO systemd.services.lock-on-sleep (lock screen before sleep)
      # TODO services.logind lid switch / idle suspend (was broken on hyprland; use hypridle instead)

      # allow running framework-tool (framework hw control) without a sudo
      # password prompt every time
      security.sudo.extraRules = [
        {
          users = [ "alexis" ];
          commands = [
            {
              command = "/run/current-system/sw/bin/framework-tool";
              options = [ "NOPASSWD" ];
            }
          ];
        }
      ];

      users.users.alexis = {
        isNormalUser = true;
        extraGroups = [
          "wheel"
          "networkmanager"
          "audio"
          "video"
        ];
        initialPassword = "changeme"; # TODO swap for hashedPasswordFile (sops secret)
      };
    };
}
