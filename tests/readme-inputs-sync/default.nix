# The `readme-inputs-sync` check in flake.nix: verifies that every
# non-infrastructure flake input in `flake.nix` appears in the
# `## Aggregated repos` table in `README.md`, and vice versa.
{
  pkgs,
  readmePath,
  expectedInputs,
}:
let
  inherit (pkgs) lib;

  lines = lib.splitString "\n" (builtins.readFile readmePath);

  parsed =
    lib.foldl'
      (
        acc: line:
        if line == "## Aggregated repos" then
          acc // { inSection = true; }
        else if acc.inSection && lib.hasPrefix "## " line then
          acc // { inSection = false; }
        else if acc.inSection then
          let
            m = builtins.match "\\|[[:space:]]*`([^`]+)`[[:space:]]*\\|.*" line;
          in
          if m != null then acc // { rows = acc.rows ++ [ (builtins.head m) ]; } else acc
        else
          acc
      )
      {
        inSection = false;
        rows = [ ];
      }
      lines;

  readmeRows = parsed.rows;
  readmeInputs = lib.sort builtins.lessThan (lib.unique readmeRows);
  flakeInputs = lib.sort builtins.lessThan (lib.unique expectedInputs);

  missingFromReadme = lib.subtractLists readmeInputs flakeInputs;
  extraInReadme = lib.subtractLists flakeInputs readmeInputs;
in
assert lib.assertMsg (
  lib.length readmeRows == lib.length readmeInputs
) "README.md `## Aggregated repos` contains duplicate input entries.";
assert lib.assertMsg (missingFromReadme == [ ] && extraInReadme == [ ]) (
  "README.md `## Aggregated repos` is out of sync with flake.nix aggregated inputs.\n"
  + lib.optionalString (
    missingFromReadme != [ ]
  ) "  Missing from README.md: ${lib.concatStringsSep ", " missingFromReadme}\n"
  + lib.optionalString (
    extraInReadme != [ ]
  ) "  Listed in README.md but not in flake.nix: ${lib.concatStringsSep ", " extraInReadme}\n"
);
pkgs.writeText "readme-inputs-sync" (builtins.toJSON readmeInputs)
