{
  inputs = {
    github = {
      type = "github";
      owner = "NixOS";
      repo = "nixpkgs";
    };

    gitlab = {
      type = "gitlab";
      owner = "gitlab-org";
      repo = "gitlab";
      flake = false;
    };

    sourcehut = {
      type = "sourcehut";
      owner = "~misterio";
      repo = "nix-colors";
    };

    tarball = {
      type = "tarball";
      url = "https://git.lix.systems/lix-project/lix/archive/main.tar.gz";
    };

    git = {
      type = "git";
      url = "https://github.com/NixOS/patchelf";
      ref = "master";
      flake = false;
    };

    path = {
      url = "path:./path-input";
    };

    file = {
      type = "file";
      url = "https://raw.githubusercontent.com/NixOS/nix/master/README.md";
      flake = false;
    };
    indirect = {
      type = "indirect";
      id = "nixpkgs";
    };
  };

  outputs = inputs: {
    inherit inputs;
  };
}
