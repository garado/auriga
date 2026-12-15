# █░█ █▄█ █▀█ █▀█ █░░ ▄▀█ █▄░█ █▀▄
# █▀█ ░█░ █▀▀ █▀▄ █▄▄ █▀█ █░▀█ █▄▀

# I fucking hate hyprland i need to find a new wm

{
  flake.modules.nixos.hyprland =
    { pkgs, ... }:
    {
      programs.hyprland.enable = true;
    };

  flake.modules.homeManager.hyprland =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [
        brightnessctl
        playerctl
        wl-clipboard
        libnotify
        grimblast
        awww
      ];

      wayland.windowManager.hyprland = {
        enable = true;
        systemd.enable = true;
        configType = "lua";

        extraConfig = ''
          hl.env("XCURSOR_THEME", "Bibata-Modern-Classic")
          hl.env("XCURSOR_SIZE", "24")
          hl.env("HYPRCURSOR_THEME", "Bibata-Modern-Classic")
          hl.env("HYPRCURSOR_SIZE", "24")

          hl.config({
            misc = {
              disable_hyprland_logo = true,
              disable_splash_rendering = true,
              enable_swallow = true,
              mouse_move_focuses_monitor = true,
              animate_manual_resizes = true,
              force_default_wallpaper = 0,
            },
            input = {
              kb_layout = "us",
              follow_mouse = 1,
              sensitivity = 0,
              touchpad = {
                natural_scroll = false,
              },
            },
            general = {
              gaps_in = 5,
              gaps_out = 15,
              border_size = 2,
              layout = "dwindle",
              col = {
                active_border = "rgba(7d6a4faa)",
                inactive_border = "rgba(141414aa)",
              },
            },
            decoration = {
              rounding = 10,
              shadow = {
                enabled = true,
                range = 10,
                render_power = 3,
                color = "rgba(1a1a1aee)",
              },
            },
          })

          hl.animation({ leaf = "workspaces", enabled = true, speed = 2, bezier = "default", style = "slidevert" })
          hl.animation({ leaf = "windows", enabled = true, speed = 2, bezier = "default", style = "slide" })
          hl.animation({ leaf = "windowsMove", enabled = true, speed = 2, bezier = "default" })

          local mainMod = "SUPER"

          hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SINK@ toggle"), { locked = true })
          hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })
          hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
          hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
          hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl set 10%+"), { locked = true, repeating = true })
          hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 10%-"), { locked = true, repeating = true })
          hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_SINK@ 5%- --limit 1"), { locked = true, repeating = true })
          hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_SINK@ 5%+ --limit 1"), { locked = true, repeating = true })

          hl.bind("CTRL + SHIFT + W", hl.dsp.window.kill())

          hl.bind("ALT + SHIFT + L", hl.dsp.exec_cmd("astal -i lock lock"))
          hl.bind("ALT + SHIFT + R", hl.dsp.exec_cmd("pkill labyrinthine ; labyrinthine"))

          hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("grimblast copy area"))

          hl.bind(mainMod .. " + RETURN", hl.dsp.exec_cmd("kitty"))
          hl.bind(mainMod .. " + J", hl.dsp.exec_cmd("labyrinthine-ctl toggle dash"))
          hl.bind(mainMod .. " + H", hl.dsp.exec_cmd("labyrinthine-ctl toggle utility"))
          hl.bind(mainMod .. " + L", hl.dsp.exec_cmd("labyrinthine-ctl toggle control"))
          hl.bind(mainMod .. " + R", hl.dsp.exec_cmd("labyrinthine-ctl toggle launcher"))

          hl.bind("ALT + TAB", hl.dsp.window.cycle_next())
          hl.bind("ALT + SHIFT + TAB", hl.dsp.window.cycle_next({ previous = true }))
          hl.bind("ALT + H", hl.dsp.focus({ direction = "left" }))
          hl.bind("ALT + L", hl.dsp.focus({ direction = "right" }))
          hl.bind("ALT + J", hl.dsp.focus({ direction = "up" }))
          hl.bind("ALT + K", hl.dsp.focus({ direction = "down" }))

          for i = 1, 9 do
            hl.bind("ALT + " .. i, hl.dsp.focus({ workspace = i }))
            hl.bind("ALT + SHIFT + " .. i, hl.dsp.window.move({ workspace = i }))
          end

          hl.bind(mainMod .. " + TAB", hl.dsp.focus({ workspace = "+1" }))
          hl.bind(mainMod .. " + SHIFT + TAB", hl.dsp.focus({ workspace = "-1" }))

          hl.bind("ALT + CTRL + H", hl.dsp.window.resize({ x = -90, y = 0, relative = true }))
          hl.bind("ALT + CTRL + L", hl.dsp.window.resize({ x = 90, y = 0, relative = true }))
          hl.bind("ALT + CTRL + J", hl.dsp.window.resize({ x = 0, y = 90, relative = true }))
          hl.bind("ALT + CTRL + K", hl.dsp.window.resize({ x = 0, y = -90, relative = true }))

          hl.bind("ALT + SHIFT + H", hl.dsp.window.move({ direction = "left" }))
          hl.bind("ALT + SHIFT + L", hl.dsp.window.move({ direction = "right" }))
          hl.bind("ALT + SHIFT + J", hl.dsp.window.move({ direction = "up" }))
          hl.bind("ALT + SHIFT + K", hl.dsp.window.move({ direction = "down" }))

          hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen())
          hl.bind(mainMod .. " + M", hl.dsp.window.fullscreen({ mode = 1 }))
          hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }))
          hl.bind(mainMod .. " + S", hl.dsp.window.pin())

          hl.bind(mainMod .. " + SHIFT + H", hl.dsp.focus({ monitor = "left" }))
          hl.bind(mainMod .. " + SHIFT + J", hl.dsp.focus({ monitor = "down" }))
          hl.bind(mainMod .. " + SHIFT + K", hl.dsp.focus({ monitor = "up" }))
          hl.bind(mainMod .. " + SHIFT + L", hl.dsp.focus({ monitor = "right" }))

          hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
          hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
        '';
      };
    };
}
