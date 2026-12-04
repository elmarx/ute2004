# ICH WILL UNREAL TOURNAMENT SPIELEN

Nix flake to run an Unreal Tournament 2004 dedicated server on NixOS, using the
[OldUnreal](https://github.com/OldUnreal/UT2004Patches) community patch.

## WAS IST DAS DENN, WAS IST GESCHEHEN

- `packages.x86_64-linux.default`: the full game
- `packages.x86_64-linux.server`: slim variant without client binaries, music, etc.
- `nixosModules.ute2004-dedicated`: hardened systemd service (`services.ute2004-dedicated`)

The game files are downloaded from [files.oldunreal.net](https://files.oldunreal.net), the
package is unfree. Building it downloads the ~3 GB ISO and produces a ~5.6 GB store path.

## STARTE DAS VERDAMMTE SPIEL

Example: install a fresh server (e.g. a cloud VM booted into any Linux with root SSH access)
with [nixos-anywhere](https://github.com/nix-community/nixos-anywhere) and
[disko](https://github.com/nix-community/disko).

`flake.nix`:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";
    ute2004.url = "github:elmarx/ute2004";
    ute2004.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { nixpkgs, disko, ute2004, ... }: {
    nixosConfigurations.ut = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        disko.nixosModules.disko
        ute2004.nixosModules.ute2004-dedicated
        ./hardware-configuration.nix
        ./configuration.nix
      ];
    };
  };
}
```

`configuration.nix`:

```nix
{
  boot.loader.grub = {
    enable = true;
    efiSupport = true;
    efiInstallAsRemovable = true;
  };

  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/sda";
    content = {
      type = "gpt";
      partitions = {
        boot = { size = "1M"; type = "EF02"; };
        esp = {
          size = "512M";
          type = "EF00";
          content = { type = "filesystem"; format = "vfat"; mountpoint = "/boot"; };
        };
        root = {
          size = "100%";
          content = { type = "filesystem"; format = "ext4"; mountpoint = "/"; };
        };
      };
    };
  };

  services.openssh.enable = true;
  users.users.root.openssh.authorizedKeys.keys = [ "ssh-ed25519 AAAA..." ];

  security.acme = {
    acceptTerms = true;
    defaults.email = "you@example.org";
  };

  services.ute2004-dedicated = {
    enable = true;
    openFirewall = true;
    map = "ONS-Torlan";
    gameType = "Onslaught.ONSOnslaughtGame";
    urlOptions.MaxPlayers = 16;
    # kept out of the Nix store, see below
    adminPasswordFile = "/etc/ute2004/admin-password";
    webAdmin = {
      enable = true;
      # https://ut.example.org/ServerAdmin/, needs DNS pointing to the server
      virtualHost = "ut.example.org";
    };
    settings."Engine.GameReplicationInfo".ServerName = "My UT2004 Server";
  };

  system.stateVersion = "26.11";
}
```

## JETZT GEHTS LOS, JETZT GEHTS LOS

Install, generating `hardware-configuration.nix` on the target and copying the admin password
to it. `--build-on remote` makes the server download the game itself instead of uploading
the ~6 GB closure from your machine:

```sh
touch hardware-configuration.nix && git add .   # flakes only see tracked files

mkdir -p extra/etc/ute2004
openssl rand -base64 18 > extra/etc/ute2004/admin-password
chmod 0400 extra/etc/ute2004/admin-password

nixos-anywhere --flake .#ut \
  --generate-hardware-config nixos-generate-config ./hardware-configuration.nix \
  --build-on remote \
  --extra-files extra \
  --target-host root@ut.example.org
```

Later changes can be deployed with
`nixos-rebuild switch --flake .#ut --target-host root@ut.example.org --build-host root@ut.example.org`.

## AUS DEM WEG

`UT2004.ini` lives in `/var/lib/ute2004/System/` and is created from the game's defaults on first
start. On every start the module merges `settings` (and the passwords) into it; everything else,
e.g. changes made in the web admin, is kept.

| Option | Default | |
|---|---|---|
| `map` | `DM-Rankin` | start map |
| `gameType` | `XGame.xDeathMatch` | game type class |
| `urlOptions` | `{ }` | `?Key=Value` options for the server URL, e.g. `MaxPlayers`, `Mutator` |
| `port` | `7777` | UDP game port, the server also uses `port + 1` and `port + 10` |
| `openFirewall` | `false` | open game/query ports, and HTTP(S) or the web admin port |
| `webAdmin.enable` | `false` | built-in web admin, user `admin` |
| `webAdmin.port` | `8075` | |
| `webAdmin.virtualHost` | `null` | serve the web admin via nginx with Let's Encrypt |
| `adminPasswordFile` | `null` | admin password (web admin and in-game `adminlogin`) |
| `gamePasswordFile` | `null` | password required to join |
| `settings` | `{ }` | `UT2004.ini` overrides, `{ "Section" = { Key = value; }; }` |

Administrate via the web admin, or in-game with `adminlogin <password>`
followed by `admin <command>`.

## MAN MACH HINNE

```sh
nix build .#server
nix flake check   # NixOS VM test
```
