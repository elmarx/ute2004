# Mirrors the steps of OldUnreal's installer:
# https://github.com/OldUnreal/FullGameInstallers/blob/master/Linux/install-ut2004.sh
{ lib
, stdenv
, fetchurl
, p7zip
, unshield
}:

let
  iso = fetchurl {
    url = "https://files.oldunreal.net/UT2004.ISO";
    hash = "sha256-Q+kYKuILy8D29FiP7mwbM2wmHxRlQDEYoZc7CbGiJUE=";
  };
in
stdenv.mkDerivation {
  pname = "ut2004";
  version = "3369"; # base game; patch version tracked separately

  src = iso;
  dontUnpack = true;

  nativeBuildInputs = [ p7zip unshield ];

  buildPhase = ''
    # 1. Extract ISO → staging/
    7z x ${iso} -y -aoa -bso0 -bse2 -snl \
      -xr!AutoRunData -xr!SoNow \
      -x!'Disk1/layout.bin' -x!'Disk1/Setup.*' -x!'Disk1/setup.*' \
      '-x!*.*' \
      -ostaging

    # 2. Collect all .cab / .hdr files from DiskN folders into one place
    mkdir -p staging/Cabs
    for disk in staging/Disk*/; do
      for f in "$disk"*.cab "$disk"*.hdr; do
        [ -f "$f" ] && ln -sf "$(realpath "$f")" staging/Cabs/"''${f##*/}"
      done
    done

    # 3. Extract InstallShield cabinets → staging/Data/
    mkdir -p staging/Data
    unshield -d staging/Data x staging/Cabs/data1.cab
  '';

  installPhase = ''
    staging=$PWD/staging/Data

    # Remove Windows-only files
    rm -f "$staging"/All_UT2004.EXE/*.exe  2>/dev/null || true
    rm -f "$staging"/English_Sounds_Speech_System_Help/System/*.bat \
          "$staging"/English_Sounds_Speech_System_Help/System/*.dll \
          "$staging"/English_Sounds_Speech_System_Help/System/*.exe 2>/dev/null || true

    mkdir -p $out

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

    for src in "''${!targets[@]}"; do
      dest="''${targets[$src]}"
      mkdir -p "$out/$dest"
      cp -r "$staging/$src/." "$out/$dest/"
    done

    # English_Sounds_Speech_System_Help has no fixed sub-target; copy contents directly
    cp -r "$staging/English_Sounds_Speech_System_Help/." "$out/"

    # US_License (present in primary ISO, absent in archive.org backup)
    [ -d "$staging/US_License.int" ] && cp -r "$staging/US_License.int/." "$out/System/"

    # Clean up staging so Nix doesn't copy it into $out
    rm -rf staging
  '';

  meta = with lib; {
    description = "Unreal Tournament 2004 (base game data)";
    homepage = "https://oldunreal.com";
    license = licenses.unfreeRedistributable;
    platforms = platforms.linux;
    maintainers = [ ];
  };
}
