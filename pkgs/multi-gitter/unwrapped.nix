{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:

buildGoModule rec {
  pname = "multi-gitter";
  version = "0.64.0";

  src = fetchFromGitHub {
    owner = "lindell";
    repo = "multi-gitter";
    tag = "v${version}";
    hash = "sha256-0LDGBmA+Dafc1tAnaSbHJFyuBV0Z8UMHn48C7pr/Nmg=";
  };

  vendorHash = "sha256-rRlFx3N/YoeS1JF5KkOdK4OuM9FCda0BDmWptTUfSJE=";

  subPackages = [ "." ];

  ldflags = [
    "-s"
    "-w"
    "-X main.version=${version}"
  ];

  # Upstream tests spawn git subprocesses and local HTTP/SCM mocks;
  # we run our own wrapper unit suite in `nix flake check`.
  doCheck = false;

  meta = {
    description = "Update multiple repositories in bulk";
    homepage = "https://github.com/lindell/multi-gitter";
    changelog = "https://github.com/lindell/multi-gitter/releases/tag/v${version}";
    license = lib.licenses.asl20;
    mainProgram = "multi-gitter";
  };
}
