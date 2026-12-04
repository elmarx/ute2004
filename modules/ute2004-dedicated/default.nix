self:
{ config, lib, pkgs, utils, ... }:
let
  cfg = config.services.ute2004-dedicated;

  stateDir = "/var/lib/ute2004";
  iniPath = "${stateDir}/.ut2004/System/UT2004.ini";

  iniValue = v:
    if lib.isBool v then (if v then "True" else "False") else toString v;

  # lists render as repeated keys, e.g. ServerPackages=
  renderIni = lib.generators.toINI {
    listsAsDuplicateKeys = true;
    mkKeyValue = lib.generators.mkKeyValueDefault { mkValueString = iniValue; } "=";
  };

  overrides = pkgs.writeText "ut2004-overrides.ini" (renderIni cfg.settings);

  url = lib.concatStrings (
    [ cfg.map "?game=${cfg.gameType}" ]
    ++ lib.mapAttrsToList (k: v: "?${k}=${iniValue v}") cfg.urlOptions
  );

  credentials =
    lib.optional (cfg.adminPasswordFile != null) "admin-password:${cfg.adminPasswordFile}"
    ++ lib.optional (cfg.gamePasswordFile != null) "game-password:${cfg.gamePasswordFile}";

  bindsPrivilegedPort = cfg.webAdmin.enable && cfg.webAdmin.port < 1024;

  proxied = cfg.webAdmin.enable && cfg.webAdmin.virtualHost != null;

  preStart = pkgs.writeShellScript "ute2004-dedicated-prestart" ''
    set -euo pipefail
    PATH=${lib.makeBinPath [ pkgs.coreutils pkgs.gawk ]}

    merge() {
      awk -f ${./merge-ini.awk} "$1" ${lib.escapeShellArg iniPath} > ${lib.escapeShellArg iniPath}.tmp
      mv ${lib.escapeShellArg iniPath}.tmp ${lib.escapeShellArg iniPath}
    }

    mkdir -p "$(dirname ${lib.escapeShellArg iniPath})"
    if [ ! -e ${lib.escapeShellArg iniPath} ]; then
      install -m 0600 ${cfg.package}/System/Default.ini ${lib.escapeShellArg iniPath}
    fi

    merge ${overrides}

    # secrets are merged at runtime so they never end up in the Nix store
    secrets=$(mktemp)
    trap 'rm -f "$secrets"' EXIT
    {
      echo '[Engine.AccessControl]'
      ${lib.optionalString (cfg.adminPasswordFile != null) ''
        printf 'AdminPassword=%s\n' "$(< "$CREDENTIALS_DIRECTORY/admin-password")"
      ''}
      ${lib.optionalString (cfg.gamePasswordFile != null) ''
        printf 'GamePassword=%s\n' "$(< "$CREDENTIALS_DIRECTORY/game-password")"
      ''}
    } > "$secrets"
    merge "$secrets"
  '';
in
{
  options.services.ute2004-dedicated = {
    enable = lib.mkEnableOption "Unreal Tournament 2004 dedicated server";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.server;
      defaultText = lib.literalExpression "self.packages.\${system}.server";
      description = "The UT2004 package to use.";
    };

    map = lib.mkOption {
      type = lib.types.str;
      default = "DM-Rankin";
      description = "Map to start the server with.";
    };

    gameType = lib.mkOption {
      type = lib.types.str;
      default = "XGame.xDeathMatch";
      example = "Onslaught.ONSOnslaughtGame";
      description = "Game type class.";
    };

    urlOptions = lib.mkOption {
      type = with lib.types; attrsOf (oneOf [ str int bool ]);
      default = { };
      example = { MaxPlayers = 12; GoalScore = 30; Mutator = "XGame.MutInstaGib"; };
      description = "Additional `?Key=Value` options appended to the server URL.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 7777;
      description = ''
        UDP game port. The server additionally uses `port + 1` (query) and
        `port + 10` (GameSpy query).
      '';
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Open the game and query ports. Also opens the web admin port, or
        HTTP/HTTPS if the web admin is served via
        {option}`services.ute2004-dedicated.webAdmin.virtualHost`.
      '';
    };

    webAdmin = {
      enable = lib.mkEnableOption "the built-in web admin interface";
      port = lib.mkOption {
        type = lib.types.port;
        default = 8075;
        description = "TCP port of the web admin interface.";
      };
      virtualHost = lib.mkOption {
        type = with lib.types; nullOr str;
        default = null;
        example = "ute.example.org";
        description = ''
          Serve the web admin via an nginx virtual host with this name, using
          HTTPS with a Let's Encrypt certificate. The web admin port itself is
          then not opened in the firewall.

          Requires {option}`security.acme.acceptTerms` and
          {option}`security.acme.defaults.email` to be set.
        '';
      };
    };

    adminPasswordFile = lib.mkOption {
      type = with lib.types; nullOr path;
      default = null;
      description = "File containing the admin (and web admin) password.";
    };

    gamePasswordFile = lib.mkOption {
      type = with lib.types; nullOr path;
      default = null;
      description = "File containing the password players need to join.";
    };

    settings = lib.mkOption {
      type = with lib.types;
        let value = oneOf [ str int bool ];
        in attrsOf (attrsOf (either value (listOf value)));
      default = { };
      example = {
        "Engine.GameReplicationInfo" = {
          ServerName = "My UT2004 Server";
          MessageOfTheDay = "Have fun!";
        };
      };
      description = ''
        Overrides for `UT2004.ini`, applied on every start. Each key replaces
        all occurrences of that key in its section; lists produce repeated
        keys. Settings not listed here are left untouched, so changes made via
        the web admin persist unless they are declared here.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.ute2004-dedicated.settings = {
      URL.Port = lib.mkDefault cfg.port;
      "UWeb.WebServer" = {
        bEnabled = lib.mkDefault cfg.webAdmin.enable;
        ListenPort = lib.mkDefault cfg.webAdmin.port;
      };
    };

    networking.firewall = lib.mkIf cfg.openFirewall {
      allowedUDPPorts = [ cfg.port (cfg.port + 1) (cfg.port + 10) ];
      allowedTCPPorts =
        if proxied then [ 80 443 ]
        else lib.optional cfg.webAdmin.enable cfg.webAdmin.port;
    };

    services.nginx = lib.mkIf proxied {
      enable = true;
      recommendedProxySettings = true;
      recommendedTlsSettings = true;
      virtualHosts.${cfg.webAdmin.virtualHost} = {
        enableACME = true;
        forceSSL = true;
        locations."/".proxyPass = "http://127.0.0.1:${toString cfg.webAdmin.port}";
      };
    };

    systemd.services.ute2004-dedicated = {
      description = "Unreal Tournament 2004 dedicated server";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      environment.HOME = stateDir;
      serviceConfig = {
        ExecStartPre = preStart;
        ExecStart = utils.escapeSystemdExecArgs [ "${cfg.package}/System/UCC" "server" url ];
        WorkingDirectory = "${cfg.package}/System";
        Restart = "on-failure";
        RestartSec = 5;

        DynamicUser = true;
        StateDirectory = "ute2004";
        StateDirectoryMode = "0700";
        LoadCredential = credentials;
        UMask = "0077";

        AmbientCapabilities = lib.optional bindsPrivilegedPort "CAP_NET_BIND_SERVICE";
        CapabilityBoundingSet = if bindsPrivilegedPort then [ "CAP_NET_BIND_SERVICE" ] else [ "" ];
        NoNewPrivileges = true;
        PrivateDevices = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        ProtectClock = true;
        ProtectControlGroups = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectProc = "invisible";
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        RestrictAddressFamilies = [ "AF_INET" "AF_INET6" "AF_UNIX" ];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        SystemCallArchitectures = "native";
        SystemCallFilter = [ "@system-service" "~@privileged" ];
      };
    };
  };
}
