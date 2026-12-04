self:
{ pkgs, ... }:
{
  name = "ute2004-dedicated";

  nodes.machine = {
    imports = [ self.nixosModules.ute2004-dedicated ];
    virtualisation.memorySize = 2048;
    services.ute2004-dedicated = {
      enable = true;
      openFirewall = true;
      webAdmin.enable = true;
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

    machine.succeed(f"grep -qx 'ServerName=NixOS Test' {ini}")
    machine.succeed(f"grep -qx 'AdminPassword=hunter2' {ini}")
    machine.succeed(f"grep -qx 'bEnabled=True' {ini}")

    # the overrides are applied idempotently across restarts
    machine.systemctl("restart ute2004-dedicated.service")
    machine.wait_until_succeeds("ss -Hlun 'sport = :7777' | grep -q .", timeout=180)
    machine.succeed(f"test $(grep -c '^ServerName=' {ini}) -eq 1")
  '';
}
