{
  lib,
  callPackage,
  writeShellApplication,
  git,
}:
let
  unwrapped = callPackage ./unwrapped.nix { };
in
writeShellApplication {
  name = "multi-gitter";
  runtimeInputs = [ git ];
  runtimeEnv = {
    MULTI_GITTER_DEFAULT_BIN = lib.getExe unwrapped;
  };
  text = builtins.readFile ./multi-gitter-wrapper.sh;
  passthru = {
    inherit unwrapped;
  };
  meta = unwrapped.meta // {
    description = "Guarded multi-gitter wrapper enforcing safe cmd-git, ssh-auth, manual-commit, and push-only flags";
    mainProgram = "multi-gitter";
  };
}
