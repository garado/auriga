# █░█ █▀█ █▀▄▀█ █▀▀ █▄▄ █▀█ ▀▄▀ █▀▀
# █▀█ █▄█ █░▀░█ ██▄ █▄█ █▄█ █░█ █▀░

# Home inventory management system.

{
  flake.modules.nixos.homebox = {
    imports = [ ./_docker-compose.nix ];

    # check for newer homebox versions on every start
    virtualisation.oci-containers.containers.homebox.pull = "newer";
  };
}
