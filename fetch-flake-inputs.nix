# Parse `flake.lock`, fetch/resolve all lock nodes, and expose two views:
# - `nodes`: upstream `call-flake.nix` override shape
# - `graph`: human-friendly fetched graph with resolved input edges
{
  root ? ./.,
  lockFile ? root + "/flake.lock",
  fetchTree ? import ./fetch-tree.nix { inherit root; },
  overrides ? [ ],
  dummyFlake ? ./dummy-flake,
}:
let
  inherit (builtins)
    foldl'
    fromJSON
    getAttr
    hasAttr
    head
    isList
    mapAttrs
    readFile
    removeAttrs
    stringLength
    substring
    tail
    ;

  hasPrefix = prefix: s: substring 0 (stringLength prefix) s == prefix;

  removePrefix =
    prefix: s:
    if hasPrefix prefix s then
      substring (stringLength prefix) (stringLength s - stringLength prefix) s
    else
      s;

  # Compute `dir` for upstream override nodes by expressing the final flake
  # path relative to the fetched source root.
  pathSuffix =
    base: full:
    let
      baseStr = toString base;
      fullStr = toString full;
    in
    if baseStr == fullStr then
      ""
    else if hasPrefix (baseStr + "/") fullStr then
      removePrefix (baseStr + "/") fullStr
    else
      throw "outPath `${fullStr}` is not under src `${baseStr}`";

  # Upstream-facing override map: `{ <node-id> = { sourceInfo; dir ? ...; }; }`.
  overrideNodes = mapAttrs (
    _: node:
    {
      sourceInfo = node.sourceInfo;
    }
    // (
      let
        dir = pathSuffix node.src node.outPath;
      in
      if dir == "" then { } else { inherit dir; }
    )
  ) graphNodes;

  lockFileStr = readFile lockFile;
  lock = fromJSON lockFileStr;

  # Resolve a lock input spec into the final lock node id. List values are
  # `follows` paths rooted at `lock.root`.
  resolveInput =
    inputSpec: if isList inputSpec then getInputByPath lock.root inputSpec else inputSpec;

  getInputByPath =
    nodeName: path:
    if path == [ ] then
      nodeName
    else
      getInputByPath (resolveInput lock.nodes.${nodeName}.inputs.${head path}) (tail path);

  # `override.value = null` means “replace this input with a dummy empty flake”,
  # similar in spirit to disabling an input via `follows = ""` at the flake API.
  normalizeOverrideValue =
    value:
    if value == null then
      {
        sourceInfo = {
          outPath = dummyFlake;
        };
      }
    else
      value;

  # User-facing override API: list of `{ path = [ ... ]; value = ...; }`
  # entries. Paths are resolved to lock node ids here so callers never need to
  # know names like `nixpkgs_2`.
  overridesByNodeId = foldl' (
    acc: override:
    let
      nodeId = getInputByPath lock.root override.path;
    in
    if hasAttr nodeId acc then
      throw "duplicate override for resolved node ${nodeId}"
    else
      acc
      // {
        ${nodeId} = normalizeOverrideValue override.value;
      }
  ) { } overrides;

  # Human/debug graph keyed by raw lock node id. Relative `path` nodes reuse
  # the parent source root and only adjust `outPath`.
  graphNodes = mapAttrs (
    key: rawNode:
    let
      hasOverride = hasAttr key overridesByNodeId;
      override = if hasOverride then getAttr key overridesByNodeId else null;

      hasLocked = rawNode ? locked;
      locked = if hasLocked then rawNode.locked else null;

      isRelative =
        hasLocked && (locked.type or null) == "path" && builtins.substring 0 1 locked.path != "/";

      parentNode =
        if rawNode ? parent then
          graphNodes.${getInputByPath lock.root rawNode.parent}
        else if isRelative then
          graphNodes.${lock.root}
        else
          null;

      sourceInfo =
        if hasOverride then
          override.sourceInfo
        else if isRelative then
          parentNode.sourceInfo
        else if hasLocked then
          fetchTree (removeAttrs locked [ "dir" ])
        else
          {
            outPath = root;
          };

      subdir =
        if hasOverride && override ? dir then
          override.dir
        else if hasLocked then
          locked.dir or ""
        else
          "";

      outPath =
        if !hasOverride && isRelative then
          parentNode.outPath + (if locked.path == "" then "" else "/" + locked.path)
        else
          sourceInfo.outPath + (if subdir == "" then "" else "/" + subdir);
    in
    {
      name = key;
      src = sourceInfo.outPath;
      inherit outPath sourceInfo;

      isFlake = rawNode.flake or true;
      locked = rawNode.locked or null;
      original = rawNode.original or null;

      inputs = mapAttrs (_: inputSpec: graphNodes.${resolveInput inputSpec}) (rawNode.inputs or { });

      raw = rawNode;
    }
  ) lock.nodes;
in
# Output schema:
# - `lockFileStr`: original lock file JSON string for upstream `call-flake.nix`
# - `lock`: parsed lock file attrset
# - `nodes`: upstream override node map
# - `graph`: human-friendly fetched graph
{
  inherit lock lockFileStr;

  # Upstream `call-flake.nix` override shape: { <node-id> = { sourceInfo; dir ? ...; }; }
  nodes = overrideNodes;

  graph = {
    root = graphNodes.${lock.root};
    nodes = graphNodes;
  };
}
