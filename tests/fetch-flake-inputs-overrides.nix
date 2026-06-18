let
  root = ./all-input-types;

  upstream = import ../call-flake.nix;

  mkFetched =
    overrides:
    import ../fetch-flake-inputs.nix {
      inherit root overrides;
      lockFile = root + "/flake.lock";
    };

  call =
    overrides:
    let
      fetched = mkFetched overrides;
    in
    upstream fetched;

  noOverrides = mkFetched [ ];
  noOverridesFlake = call [ ];

  pathOverride = [
    {
      path = [ "path" ];
      value = {
        sourceInfo = {
          outPath = root;
        };
        dir = "path-input";
      };
    }
  ];

  githubDirOverride = [
    {
      path = [ "github" ];
      value = {
        sourceInfo = {
          outPath = root;
        };
        dir = "path-input";
      };
    }
  ];

  rootDirOverride = [
    {
      path = [ ];
      value = {
        sourceInfo = {
          outPath = root;
        };
        dir = "path-input";
      };
    }
  ];

  transitiveOverride = [
    {
      path = [
        "tarball"
        "nixpkgs"
      ];
      value = {
        sourceInfo = {
          outPath = root + "/path-input";
        };
      };
    }
  ];

  nullOverride = [
    {
      path = [ "github" ];
      value = null;
    }
  ];

  fetchedPathOverride = mkFetched pathOverride;
  fetchedTransitiveOverride = mkFetched transitiveOverride;
  fetchedNullOverride = mkFetched nullOverride;

  flakePathOverride = call pathOverride;
  flakeGithubDirOverride = call githubDirOverride;
  flakeRootDirOverride = call rootDirOverride;
  flakeNullOverride = call nullOverride;
in
assert
  builtins.attrNames noOverrides.graph.root.inputs == [
    "file"
    "git"
    "github"
    "gitlab"
    "indirect"
    "path"
    "sourcehut"
    "tarball"
  ];
assert noOverrides.graph.nodes.path.src == root;
assert noOverrides.graph.nodes.path.outPath == root + "/path-input";
assert fetchedPathOverride.nodes.path.dir == "path-input";
assert flakePathOverride.inputs.path.pathInput == true;
assert flakeGithubDirOverride.inputs.github.pathInput == true;
assert flakeRootDirOverride.pathInput == true;
assert fetchedTransitiveOverride.graph.nodes.tarball.inputs.nixpkgs.name == "nixpkgs_2";
assert fetchedTransitiveOverride.nodes.nixpkgs_2.sourceInfo.outPath == root + "/path-input";
assert fetchedNullOverride.nodes.github.sourceInfo.outPath == ../dummy-flake;
assert
  builtins.attrNames flakeNullOverride.inputs.github == [
    "_type"
    "inputs"
    "outPath"
    "outputs"
    "sourceInfo"
  ];
{
  ok = true;
  tests = [
    "base graph"
    "relative path node"
    "path override with dir"
    "github override with dir"
    "root override with dir"
    "transitive override resolution"
    "null override via dummy flake"
  ];
}
