# Mirrors the steps of OldUnreal's installer:
# https://github.com/OldUnreal/FullGameInstallers/blob/master/Linux/install-ut2004.sh
{ lib
, stdenv
, fetchurl
, autoPatchelfHook
, libglvnd
, p7zip
, unshield
  # omit client-only content (music, manual, renderers, audio, game binary)
, serverOnly ? false
}:

stdenv.mkDerivation (finalAttrs: {
  pname = if serverOnly then "ut2004-server" else "ut2004";
  version = "3374-preview-9";

  src = fetchurl {
    url = "https://files.oldunreal.net/UT2004.ISO";
    hash = "sha256-Q+kYKuILy8D29FiP7mwbM2wmHxRlQDEYoZc7CbGiJUE=";
  };

  patch = fetchurl {
    url = "https://github.com/OldUnreal/UT2004Patches/releases/download/${finalAttrs.version}/OldUnreal-UT2004Patch3374-Linux-60bd31b3.tar.bz2";
    hash = "sha256-DQjjEU3RhOVASvv3UcBxV29XP5E7OYGEFlWcMzCK6q0=";
  };

  dontUnpack = true;

  nativeBuildInputs = [ autoPatchelfHook p7zip unshield ];

  # bundled libSDL3, libopenal and libomp in System/ are picked up from $out
  buildInputs = [ stdenv.cc.cc.lib ] ++ lib.optional (!serverOnly) libglvnd;

  dontStrip = true;

  # Extract into $out instead of the build directory: the unpacked ISO needs ~9 GB, too much for
  # a tmpfs /tmp (e.g. the nixos-anywhere installer with --build-on remote). Hardlinking the files
  # into place afterwards avoids needing that space twice.
  buildPhase = ''
    staging=$out/.staging

    # 1. Extract ISO → $staging/
    7z x $src -y -aoa -bso0 -bse2 -snl \
      -xr!AutoRunData -xr!SoNow \
      -x!'Disk1/layout.bin' -x!'Disk1/Setup.*' -x!'Disk1/setup.*' \
      '-x!*.*' \
      -o"$staging"

    # 2. Collect all .cab / .hdr files from DiskN folders into one place
    mkdir -p "$staging"/Cabs
    for disk in "$staging"/Disk*/; do
      for f in "$disk"*.cab "$disk"*.hdr; do
        [ -f "$f" ] && ln -sf "$(realpath "$f")" "$staging"/Cabs/"''${f##*/}"
      done
    done

    # 3. Extract InstallShield cabinets → $staging/Data/, then drop the cabinets
    mkdir -p "$staging"/Data
    unshield -d "$staging"/Data x "$staging"/Cabs/data1.cab
    find "$staging" -mindepth 1 -maxdepth 1 ! -name Data -exec rm -rf {} +
  '';

  installPhase = ''
    staging=$out/.staging/Data

    # Remove Windows-only files
    rm -f "$staging"/All_UT2004.EXE/*.exe  2>/dev/null || true
    rm -f "$staging"/English_Sounds_Speech_System_Help/System/*.bat \
          "$staging"/English_Sounds_Speech_System_Help/System/*.dll \
          "$staging"/English_Sounds_Speech_System_Help/System/*.exe 2>/dev/null || true

    # Copy each installer group to its destination folder
    declare -A targets=(
      [All_Animations]=Animations
      [All_Benchmark]=Benchmark
      [All_ForceFeedback]=ForceFeedback
      [All_Help]=Help
      [All_KarmaData]=KarmaData
      [All_Maps]=Maps
      [All_Music]=Music
      [All_StaticMeshes]=StaticMeshes
      [All_Textures]=Textures
      [All_Web]=Web
      [All_UT2004.EXE]=System
      [English_Manual]=Manual
    )

    ${lib.optionalString serverOnly ''
      for group in All_Benchmark All_ForceFeedback All_Help All_Music English_Manual; do
        unset "targets[$group]"
      done
    ''}

    for group in "''${!targets[@]}"; do
      dest="''${targets[$group]}"
      mkdir -p "$out/$dest"
      cp -rlf "$staging/$group/." "$out/$dest/"
    done

    # English_Sounds_Speech_System_Help has no fixed sub-target; copy contents directly
    cp -rlf "$staging/English_Sounds_Speech_System_Help/." "$out/"

    # US_License (present in primary ISO, absent in archive.org backup)
    [ -d "$staging/US_License.int" ] && cp -rlf "$staging/US_License.int/." "$out/System/"

    rm -rf "$out/.staging"

    # Apply patch (tar.bz2 extracts directly over the game tree)
    tar -xjf $patch -C $out

    # only x86_64 is supported; the ARM64 binaries would fail autoPatchelf
    rm -rf $out/SystemARM64

    # The ISO ships some packages with different casing than the patch. On a
    # case-sensitive filesystem both would coexist and the stale one might win.
    for stale in Bonuspack.u Gui2K4.u Gameplay.u Ipdrv.u Skaarjpack.u \
                 StreamLineFX.u UT2K4Assault.u UT2K4AssaultFull.u XVoting.u xWebAdmin.u; do
      rm -f "$out/System/$stale"
    done
    ${lib.optionalString serverOnly ''

      rm -f $out/System/UT2004 $out/System/OpenGLDrv.so $out/System/AntiDrv.so \
            $out/System/ALAudio.so $out/System/libopenal.so*
    ''}
  '';

  meta = with lib; {
    description = "Unreal Tournament 2004" + lib.optionalString serverOnly " (dedicated server)";
    homepage = "https://oldunreal.com";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
    maintainers = [ ];
  };
})
