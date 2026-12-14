# NUR-style entrypoint.
#
# Returns a set of derivations callers can build with `nix-build -A <name>` or
# consume via `pkgs.nur.repos.nhooey.<name>` once registered with NUR.
{
  pkgs ? import <nixpkgs> { },
}:

let
  _ = pkgs;
in
{ }
