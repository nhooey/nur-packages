# The `background-items` command (Babashka pure-core reconciler under `src/`)
# that `services.background-items` runs on activation, and that
# `background-items --check` reports drift with.
{
  lib,
  stdenvNoCC,
  makeWrapper,
  babashka,
  coreutils,
}:
stdenvNoCC.mkDerivation {
  pname = "background-items";
  version = "0.2.0";

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./bb.edn
      ./src
      ./scripts
    ];
  };

  nativeBuildInputs = [ makeWrapper ];

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/bin" "$out/share/background-items"
    cp -r bb.edn src scripts "$out/share/background-items/"

    makeWrapper "${babashka}/bin/bb" "$out/bin/background-items" \
      --prefix PATH : "${lib.makeBinPath [ coreutils ]}" \
      --set-default BI_SCRIPTS_DIR "$out/share/background-items/scripts" \
      --set-default BI_SELF_BIN "$out/bin/background-items" \
      --add-flags "--config $out/share/background-items/bb.edn -m background-items.cli --"

    runHook postInstall
  '';

  meta = {
    description = "Keep listed macOS launchd jobs and login items in a configured state";
    platforms = lib.platforms.darwin;
    mainProgram = "background-items";
  };
}
