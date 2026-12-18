# Pure-Nix unit tests run by `nix-unit` (`nix flake check`).
{
  lib,
  readmePath,
  expectedInputs,
}:
let
  readmeLines = lib.splitString "\n" (builtins.readFile readmePath);
  parsedReadme =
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
      readmeLines;

  readmeRows = parsedReadme.rows;
  readmeInputs = lib.sort builtins.lessThan (lib.unique readmeRows);
  flakeInputs = lib.sort builtins.lessThan (lib.unique expectedInputs);
in
{
  readme-inputs-sync = {
    testNoDuplicateReadmeEntries = {
      expr = lib.length readmeRows;
      expected = lib.length readmeInputs;
    };

    testMissingFromReadme = {
      expr = lib.subtractLists readmeInputs flakeInputs;
      expected = [ ];
    };

    testExtraInReadme = {
      expr = lib.subtractLists flakeInputs readmeInputs;
      expected = [ ];
    };
  };
}
