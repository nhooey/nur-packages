# Pure-Nix unit tests run by `nix-unit` (`nix flake check`).
{
  lib,
  readmePath,
  expectedInputs,
}:
let
  aggregatedFor = import ../../lib/aggregated-for.nix {
    inherit lib;
    metaKeys = [ "default" ];
  };

  fakeInputs = {
    # Only `default`: promoted to the input's name.
    single.packages.sys.default = "single-default";
    # Named packages: `default` is dropped, not promoted.
    named.packages.sys = {
      default = "named-default";
      tool = "named-tool";
      shared = "from-named";
    };
    # Sorted after `named`, so its `shared` wins.
    zlast.packages.sys.shared = "from-zlast";
    # No such field, or not this system: contributes nothing.
    nofield.homeModules.default = "module";
    othersystem.packages.other.default = "other-default";
    # An empty set for this system: contributes nothing, promotes nothing.
    empty.packages.sys = { };
  };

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
  aggregated-for = {
    testPromotesDefaultAndMerges = {
      expr = aggregatedFor fakeInputs "packages" "sys";
      expected = {
        single = "single-default";
        tool = "named-tool";
        shared = "from-zlast";
      };
    };

    testMissingSystem = {
      expr = aggregatedFor fakeInputs "packages" "missing-system";
      expected = { };
    };

    testEmptyInputs = {
      expr = aggregatedFor { } "packages" "sys";
      expected = { };
    };
  };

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
