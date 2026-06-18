{
  sources ? import ./npins,
  pkgs ? import sources.nixpkgs { },
}:
pkgs.mkShell {
  nativeBuildInputs = [
    pkgs.npins
    pkgs.nixfmt
    pkgs.nixfmt-tree
  ];
}
