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

      configFile = pkgs.writeText "simplefin-config.json" (
        builtins.toJSON {
          inherit (cfg)
            user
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

      unwrapped = pkgs.writeShellApplication {
        name = "simplefin-fetch-unwrapped";
        runtimeInputs = [ pkgs.hledger ];
        runtimeEnv.SIMPLEFIN_CONFIG = configFile;
        text = ''exec ${fetchPy} "$@"'';
      };

      unitProps = {
        User = cfg.user;
        LoadCredential = "access_url:${cfg.secretFile}";
        UMask = "0077";

        # filesystem: everything read-only except the journals
        ProtectSystem = "strict";
        ReadWritePaths = cfg.journalDir;
        ProtectHome = "true";
        PrivateTmp = "true";
        PrivateDevices = "true";

        # privileges
        NoNewPrivileges = "true";
        CapabilityBoundingSet = "";
        RestrictSUIDSGID = "true";

        # kernel
        ProtectKernelTunables = "true";
        ProtectKernelModules = "true";
        ProtectKernelLogs = "true";
        ProtectControlGroups = "true";
        ProtectClock = "true";
        ProtectHostname = "true";

        # network: HTTPS out, plus AF_UNIX for DNS via nscd
        RestrictAddressFamilies = "AF_UNIX AF_INET AF_INET6";

        # misc
        RestrictNamespaces = "true";
        RestrictRealtime = "true";
        LockPersonality = "true";
        SystemCallArchitectures = "native";
        SystemCallFilter = "@system-service";
      };

      # for manual runs
      script = pkgs.writeShellApplication {
        name = "simplefin-fetch";
        runtimeEnv = {
          SIMPLEFIN_PROPS = lib.concatStringsSep "\n" (lib.mapAttrsToList (k: v: "${k}=${v}") unitProps);
          SIMPLEFIN_BIN = lib.getExe unwrapped;
        };
        text = builtins.readFile ./simplefin-fetch.sh;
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
          description = "Root-only file containing the SimpleFIN Access URL (passed in via LoadCredential)";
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
        sops.secrets."simplefin/access_url" = { };
        environment.systemPackages = [ script ];
        systemd.tmpfiles.rules = [ "d ${cfg.journalDir} 0700 ${cfg.user} - -" ];

        systemd.services.simplefin-fetch = {
          description = "Import SimpleFIN transactions into hledger";
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
          serviceConfig = unitProps // {
            Type = "oneshot";
            ExecStart = lib.getExe unwrapped;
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
