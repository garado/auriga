# █▀ █ █▀▄▀█ █▀█ █░░ █▀▀ █▀▀ █ █▄░█
# ▄█ █ █░▀░█ █▀▀ █▄▄ ██▄ █▀░ █ █░▀█

# Pull transactions from SimpleFIN Bridge and append them to an hledger journal

{
  flake.modules.nixos.simplefin =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.simplefin;

      # all settings the script reads, as one JSON file
      configFile = pkgs.writeText "simplefin-config.json" (
        builtins.toJSON {
          inherit (cfg)
            user
            secretFile
            journalDir
            rulesDir
            accountsFile
            startDate
            lookbackDays
            ;
        }
      );

      fetchPy = pkgs.writers.writePython3 "simplefin-fetch.py" {
        flakeIgnore = [ "E501" ];
      } (builtins.readFile ./simplefin-fetch.py);

      # thin wrapper: puts hledger on PATH and points the script at its config
      script = pkgs.writeShellApplication {
        name = "simplefin-fetch";
        runtimeInputs = [ pkgs.hledger ];
        runtimeEnv.SIMPLEFIN_CONFIG = configFile;
        text = ''exec ${fetchPy} "$@"'';
      };
    in
    {
      options.services.simplefin = {
        enable = lib.mkEnableOption "daily SimpleFIN -> hledger import";

        user = lib.mkOption {
          type = lib.types.str;
          description = "User to run the import as (must own the ledger files)";
        };

        secretFile = lib.mkOption {
          type = lib.types.str;
          default = config.sops.secrets."simplefin/access_url".path;
          description = "File containing the SimpleFIN Access URL";
        };

        journalDir = lib.mkOption {
          type = lib.types.str;
          description = "Directory of per-account journals; each account appends to <journalDir>/<name>.journal";
          example = "/srv/vault/Ledger/accounts";
        };

        rulesDir = lib.mkOption {
          type = lib.types.str;
          description = "Directory holding <name>.csv.rules for each account";
          example = "/srv/vault/Ledger/rules";
        };

        accountsFile = lib.mkOption {
          type = lib.types.str;
          description = "JSON file mapping SimpleFIN account id -> name.";
          example = "/srv/vault/Ledger/simplefin-accounts.json";
        };

        startDate = lib.mkOption {
          type = lib.types.str;
          description = "Never import transactions posted before this date (e.g. the opening-balance date)";
          example = "2027-01-01";
        };

        lookbackDays = lib.mkOption {
          type = lib.types.int;
          default = 14;
          description = "How far back each scheduled run fetches (overlapping transactions are deduped)";
        };

        onCalendar = lib.mkOption {
          type = lib.types.str;
          default = "06:00";
          description = "systemd OnCalendar for the daily import";
        };
      };

      config = lib.mkIf cfg.enable {
        sops.secrets."simplefin/access_url".owner = cfg.user;

        environment.systemPackages = [ script ];

        systemd.services.simplefin-fetch = {
          description = "Import SimpleFIN transactions into hledger";
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
          serviceConfig = {
            Type = "oneshot";
            User = cfg.user;
            ExecStart = lib.getExe script;
          };
        };

        systemd.timers.simplefin-fetch = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = cfg.onCalendar;
            Persistent = true;
            RandomizedDelaySec = "15m";
          };
        };
      };
    };
}
