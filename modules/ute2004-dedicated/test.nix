self:
{ pkgs, ... }:
{
  name = "ute2004-dedicated";

  nodes.machine = { lib, ... }: {
    imports = [ self.nixosModules.ute2004-dedicated ];
    virtualisation.memorySize = 2048;
    networking.hosts."127.0.0.1" = [ "ute.example.org" ];

    # no ACME in the sandbox; serve the proxy via plain HTTP instead
    security.acme = { acceptTerms = true; defaults.email = "test@example.org"; };
    services.nginx.virtualHosts."ute.example.org" = {
      enableACME = lib.mkForce false;
      forceSSL = lib.mkForce false;
    };

    services.ute2004-dedicated = {
      enable = true;
      openFirewall = true;
      webAdmin = {
        enable = true;
        virtualHost = "ute.example.org";
      };
      adminPasswordFile = pkgs.writeText "admin-password" "hunter2";
      urlOptions.MaxPlayers = 4;
      settings."Engine.GameReplicationInfo".ServerName = "NixOS Test";
    };
  };

  testScript = ''
    ini = "/var/lib/ute2004/.ut2004/System/UT2004.ini"

    machine.wait_for_unit("ute2004-dedicated.service")
    machine.wait_until_succeeds("ss -Hlun 'sport = :7777' | grep -q .", timeout=180)
    machine.wait_until_succeeds("ss -Hlun 'sport = :7787' | grep -q .", timeout=60)
    machine.wait_for_open_port(8075)

    # the web admin is reachable via nginx, but its port is not exposed
    machine.wait_for_unit("nginx.service")
    machine.succeed("curl -sfL -o /dev/null -u admin:hunter2 http://ute.example.org/ServerAdmin/")
    machine.fail("curl -s -D - -o /dev/null -u admin:hunter2 http://ute.example.org/ServerAdmin/ | grep -i '^location:.*8075'")
    machine.fail("curl -sf -o /dev/null -u admin:wrong http://ute.example.org/ServerAdmin/")
    machine.fail("iptables -S nixos-fw | grep -w 8075")
    machine.succeed("iptables -S nixos-fw | grep -w 443")

    machine.succeed(f"grep -qx 'ServerName=NixOS Test' {ini}")
    machine.succeed(f"grep -qx 'AdminPassword=hunter2' {ini}")
    machine.succeed(f"grep -qx 'bEnabled=True' {ini}")

    # the overrides are applied idempotently across restarts
    machine.systemctl("restart ute2004-dedicated.service")
    machine.wait_until_succeeds("ss -Hlun 'sport = :7777' | grep -q .", timeout=180)
    machine.succeed(f"test $(grep -c '^ServerName=' {ini}) -eq 1")
  '';
}
