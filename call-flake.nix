let
  upstream = import (
    builtins.fetchurl {
      url = "https://raw.githubusercontent.com/NixOS/nix/master/src/libflake/call-flake.nix";
      sha256 = "sha256-eNmF3fAwz1Iq44wf7kmZ9adZqLxNulCrHZX++ssltbE=";
    }
  );
in
fetched: upstream fetched.lockFileStr fetched.nodes (_: throw "unused")
