# █░█ █▀█ █▀▄▀█ █▀▀ █▄▄ █▀█ ▀▄▀ █▀▀
# █▀█ █▄█ █░▀░█ ██▄ █▄█ █▄█ █░█ █▀░

# Home inventory management system.

{
  flake.modules.nixos.homebox =
    { config, ... }:
    {
      imports = [ ./_docker-compose.nix ];

      sops.secrets."homebox/api_key_pepper".owner = "root";
      sops.templates."homebox-env".content = ''
        HBOX_AUTH_API_KEY_PEPPER=${config.sops.placeholder."homebox/api_key_pepper"}
      '';

      virtualisation.oci-containers.containers.homebox = {
        # check for newer homebox versions on every start
        pull = "newer";
        environmentFiles = [ config.sops.templates."homebox-env".path ];
      };
    };
}
