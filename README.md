# flake-ultra-polyfill

Stable-Nix helpers for consuming `flake.lock` graphs without native flake evaluation.

## What this repo has

- `fetch-tree.nix`
  - `builtins.fetchTree`-style polyfill for concrete locked inputs
  - verifies content with `narHash`
  - returns upstream-like source info attrs such as `outPath`, `narHash`, `rev`, `shortRev`, `lastModified`, `lastModifiedDate`, and `revCount`

- `fetch-flake-inputs.nix`
  - parses `flake.lock`
  - fetches/resolves all lock nodes
  - exposes:
    - `lockFileStr`
    - `lock`
    - `nodes` in upstream `call-flake.nix` override shape
    - `graph` as human-friendly resolved graph

- `call-flake.nix`
  - pinned fetch of upstream Nix `src/libflake/call-flake.nix`

- `default.nix`
  - exports `callFlake`, `fetchFlakeInputs`, and `fetchTree` from one entrypoint

- `dummy-flake/`
  - empty flake used for `override.value = null`

- `tests/`
  - pure eval tests for graph/override behavior
  - `tests/all-input-types/` fixture flake

## Why

Goal: consume flake lock graphs on stable Nix while staying close to upstream semantics.

Compared with classic `flake-compat`, this keeps more of the upstream model:

- upstream `call-flake.nix`
- full `flake.lock` node graph
- path-based overrides
- source metadata real flakes often read from `src`

## Current status

Tested:

- fixture flake with:
  - `github`
  - `gitlab`
  - `sourcehut`
  - `tarball`
  - `git`
  - `path`
  - `file`
  - `indirect`
- override cases:
  - direct input override
  - direct override with `dir`
  - root override `path = [ ]`
  - transitive override path
  - `override.value = null`
- real repo parity test against `~/nixos-config`
  - `homeConfigurations."jonahgam@extreme-creeper".activationPackage`
  - `drvPath` matched
  - output path matched

## Using `fetch-flake-inputs.nix`

Import this through a pinned tarball.

```nix
let
  polyfillSrc = builtins.fetchTarball {
    url = "https://github.com/bitbloxhub/flake-ultra-polyfill/archive/<rev>.tar.gz";
    sha256 = "sha256-...";
  };
  polyfill = import polyfillSrc;

  fetched = polyfill.fetchFlakeInputs {
    root = ./.;
    lockFile = ./flake.lock;
  };
in
fetched
```

Set `<rev>` to a pinned commit or tag.

Output shape:

```nix
{
  lockFileStr = "...";
  lock = { ... };

  nodes = {
    "<node-id>" = {
      sourceInfo = { outPath = ...; ... };
      dir = "..."; # optional
    };
  };

  graph = {
    root = ...;
    nodes = {
      "<node-id>" = {
        name = "<node-id>";
        src = ...;
        outPath = ...;
        sourceInfo = { ... };
        isFlake = true;
        locked = { ... };
        original = { ... };
        inputs = { ...resolved graph nodes... };
        raw = { ...raw lock node... };
      };
    };
  };
}
```

## Overrides API

Overrides are path-based and resolve through the lock graph.

```nix
let
  polyfillSrc = builtins.fetchTarball {
    url = "https://github.com/bitbloxhub/flake-ultra-polyfill/archive/<rev>.tar.gz";
    sha256 = "sha256-...";
  };
  polyfill = import polyfillSrc;
in
polyfill.fetchFlakeInputs {
  root = ./.;
  lockFile = ./flake.lock;
  overrides = [
    {
      path = [ "nixpkgs" ];
      value = {
        sourceInfo = {
          outPath = /path/to/local/nixpkgs;
        };
      };
    }
  ];
}
```

Subdir override:

```nix
{
  path = [ "some-input" ];
  value = {
    sourceInfo = {
      outPath = /path/to/repo;
    };
    dir = "subdir";
  };
}
```

Root override:

```nix
{
  path = [ ];
  value = {
    sourceInfo = {
      outPath = /path/to/root-flake;
    };
  };
}
```

Null override:

```nix
{
  path = [ "some-input" ];
  value = null;
}
```

`value = null` normalizes to `dummy-flake/`.

## Using `callFlake`

```nix
let
  polyfillSrc = builtins.fetchTarball {
    url = "https://github.com/bitbloxhub/flake-ultra-polyfill/archive/<rev>.tar.gz";
    sha256 = "sha256-...";
  };
  polyfill = import polyfillSrc;
  fetched = polyfill.fetchFlakeInputs {
    root = ./.;
    lockFile = ./flake.lock;
  };
  flake = polyfill.callFlake fetched;
in
flake
```

## Example `default.nix`

```nix
{
  system ? builtins.currentSystem,
  overrides ? [ ],
}:
let
  polyfillSrc = builtins.fetchTarball {
    url = "https://github.com/bitbloxhub/flake-ultra-polyfill/archive/<rev>.tar.gz";
    sha256 = "sha256-...";
  };
  polyfill = import polyfillSrc;
  fetched = polyfill.fetchFlakeInputs {
    root = ./.;
    lockFile = ./flake.lock;
    inherit overrides;
  };
  flake = polyfill.callFlake fetched;
in
flake.packages.${system}
```

## Tests

```sh
nix eval --json -f tests
```

```sh
nix eval --json -f tests/fetch-flake-inputs-overrides.nix
```

## Notes

- `fetch-tree.nix` validates content with `narHash`
- `indirect` resolution comes from the lock graph
- `graph` is for debugging and introspection
- `nodes` is the upstream-compatible override map
