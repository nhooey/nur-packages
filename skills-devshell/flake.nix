{
  description = "nur-packages dev-shell skill set — an isolated sub-flake invoked at RUNTIME by the root devShell, never a root input. The skill sources live only in THIS flake's lock, so the root nur-packages stays free of the skill mesh and transitive consumers never drag it in.";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    systems.url = "github:nix-systems/default";

    # `agent-skills-nix` is the builder library, not a skill — it provides
    # `mkDevshellSkillsFlake` (which runs `mkCombination` under the hood).
    agent-skills-nix = {
      url = "github:nhooey/agent-skills-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # agent-skills-nixpkgs' per-family combinations, surfaced through their own
    # subdir flake. nur-packages is in the Nix tooling family, so the dev shell
    # takes `combinations.nix-tooling` as its one skill source; the rest of
    # the family shares every language and tool this repository uses, so it
    # adds nothing of its own.
    agent-skills-nixpkgs-combinations = {
      url = "github:nhooey/agent-skills-nixpkgs?dir=sources/combinations";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        agent-skills-nix.follows = "agent-skills-nix";
        shell-skills.inputs.skill-authoring-skills.follows = "agent-skills-nixpkgs-combinations/skill-authoring-skills";
      };
    };
  };

  outputs =
    {
      nixpkgs,
      agent-skills-nix,
      ...
    }@inputs:
    agent-skills-nix.lib.mkDevshellSkillsFlake {
      inherit nixpkgs;
      systems = import inputs.systems;
      name = "nur-packages-devshell";
      sources = [
        { source = inputs.agent-skills-nixpkgs-combinations.combinations.nix-tooling; }
      ];
    };
}
