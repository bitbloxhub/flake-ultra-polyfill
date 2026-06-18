# Polyfill for `builtins.fetchTree` aimed at locked flake input specs.
# Returns upstream-like source info attrsets with `outPath` plus key metadata
# used by upstream `call-flake.nix` and flake code (`narHash`, `rev`,
# `shortRev`, `lastModified`, `lastModifiedDate`, `revCount`).
{
  root ? ./.,
  requireHash ? true,
}:
let
  inherit (builtins)
    baseNameOf
    fetchGit
    fetchTarball
    fetchurl
    isAttrs
    isPath
    isString
    match
    path
    pathExists
    stringLength
    substring
    throw
    ;

  hasPrefix = prefix: s: substring 0 (stringLength prefix) s == prefix;

  removePrefix =
    prefix: s:
    if hasPrefix prefix s then
      substring (stringLength prefix) (stringLength s - stringLength prefix) s
    else
      s;

  # Pure Nix Unix timestamp formatter for `lastModifiedDate`. Borrowed from
  # https://github.com/fricklerhandwerk/flake-inputs so callers that expect
  # `src.lastModifiedDate` work on stable Nix too.
  datetimeFromTimestamp =
    timestamp:
    let
      remainder = x: y: x - x / y * y;
      secondsPerDay = 86400;
      dayOfEpoch = timestamp / secondsPerDay;
      secondsOfDay = remainder timestamp secondsPerDay;
      hour = secondsOfDay / 3600;
      minute = (remainder secondsOfDay 3600) / 60;
      second = remainder timestamp 60;

      daysPerEra = 146097;
      day' = dayOfEpoch + 719468;
      era = (if day' >= 0 then day' else day' - (daysPerEra - 1)) / daysPerEra;
      dayOfEra = day' - era * daysPerEra;
      yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36524 - dayOfEra / (daysPerEra - 1)) / 365;
      year' = yearOfEra + era * 400;
      dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100);
      month' = (5 * dayOfYear + 2) / 153;
      day = dayOfYear - (153 * month' + 2) / 5 + 1;
      month = month' + (if month' < 10 then 3 else -9);
      year = year' + (if month <= 2 then 1 else 0);
    in
    {
      inherit
        year
        month
        day
        hour
        minute
        second
        ;
    };

  pad =
    length: fill: input:
    let
      str = toString input;
    in
    assert stringLength str <= length;
    assert stringLength fill == 1;
    builtins.concatStringsSep "" (builtins.genList (_: fill) (length - stringLength str)) + str;

  formatTimestamp =
    timestamp:
    with builtins.mapAttrs (name: n: if name == "year" then pad 4 "0" n else pad 2 "0" n) (
      datetimeFromTimestamp timestamp
    );
    "${year}${month}${day}${hour}${minute}${second}";

  isArchiveUrl =
    url: match ".*\\.(zip|tar|tgz|tar\\.gz|tar\\.xz|tar\\.bz2|tar\\.zst)(\\?.*)?$" url != null;

  # Relative `path` inputs are resolved against the root flake directory, not
  # against the file that calls this helper.
  resolvePath =
    p:
    if isPath p then
      p
    else if !isString p then
      throw "path input requires string or path"
    else if hasPrefix "/" p then
      path { path = /. + p; }
    else
      path { path = root + "/${removePrefix "./" p}"; };

  # Enforce locked content by re-wrapping fetched trees with `builtins.path`
  # and the locked `narHash`. `name = "source"` keeps `outPath` aligned with
  # upstream `builtins.fetchTree` for the tested cases.
  verify =
    input: fetched:
    if input ? narHash then
      path {
        path = fetched;
        sha256 = input.narHash;
        recursive = true;
        name = "source";
      }
    else if requireHash then
      throw "reproducible fetchTree polyfill requires narHash; use locked attrs from flake.lock or set requireHash = false"
    else
      fetched;

  # Preserve the source metadata that upstream `call-flake.nix` and real
  # flakes commonly read from `sourceInfo` / `src`.
  mkResult =
    input: outPath:
    {
      inherit outPath;
    }
    // (if input ? narHash then { narHash = input.narHash; } else { })
    // (
      if input ? lastModified then
        {
          lastModified = input.lastModified;
          lastModifiedDate = formatTimestamp input.lastModified;
        }
      else
        { }
    )
    // (
      if input ? rev then
        {
          rev = input.rev;
          shortRev = substring 0 7 input.rev;
        }
      else
        { }
    )
    // (if input ? revCount then { revCount = input.revCount; } else { });

  githubUrl =
    input:
    let
      host = input.host or "github.com";
      rev =
        if input ? rev then
          input.rev
        else if input ? ref then
          input.ref
        else
          "HEAD";
    in
    "https://${host}/${input.owner}/${input.repo}/archive/${rev}.tar.gz";

  gitlabUrl =
    input:
    let
      host = input.host or "gitlab.com";
      rev =
        if input ? rev then
          input.rev
        else if input ? ref then
          input.ref
        else
          "HEAD";
    in
    "https://${host}/${input.owner}/${input.repo}/-/archive/${rev}/${baseNameOf input.repo}-${rev}.tar.gz";

  sourcehutUrl =
    input:
    let
      host = input.host or "git.sr.ht";
      rev =
        if input ? rev then
          input.rev
        else if input ? ref then
          input.ref
        else
          "HEAD";
    in
    "https://${host}/${input.owner}/${input.repo}/archive/${rev}.tar.gz";

  fileFetcher =
    input:
    mkResult input (
      if (input ? unpack && input.unpack) || isArchiveUrl input.url then
        verify input (fetchTarball {
          url = input.url;
        })
      else
        verify input (fetchurl {
          url = input.url;
        })
    );

  pathFetcher =
    input:
    let
      p = resolvePath input.path;
    in
    if !pathExists p then
      throw "path input does not exist: ${toString p}"
    else
      mkResult input (verify input p);

in
input:
if !isAttrs input then
  throw "fetchTree polyfill expects attrset input"
else
  let
    type = if input ? type then input.type else throw "fetchTree input requires type";
  in
  if type == "github" then
    mkResult input (
      verify input (fetchTarball {
        url = githubUrl input;
      })
    )
  else if type == "gitlab" then
    mkResult input (
      verify input (fetchTarball {
        url = gitlabUrl input;
      })
    )
  else if type == "sourcehut" then
    mkResult input (
      verify input (fetchTarball {
        url = sourcehutUrl input;
      })
    )
  else if type == "tarball" then
    mkResult input (
      verify input (fetchTarball {
        url = input.url;
      })
    )
  else if type == "git" then
    mkResult input (
      verify input (
        fetchGit (
          {
            url = input.url;
          }
          // (if input ? ref then { ref = input.ref; } else { })
          // (if input ? rev then { rev = input.rev; } else { })
          // (if input ? submodules then { submodules = input.submodules; } else { })
          // (if input ? shallow then { shallow = input.shallow; } else { })
          // (if input ? allRefs then { allRefs = input.allRefs; } else { })
          // (if input ? verifyCommit then { verifyCommit = input.verifyCommit; } else { })
          // (if input ? publicKey then { publicKey = input.publicKey; } else { })
          // (if input ? publicKeys then { publicKeys = input.publicKeys; } else { })
        )
      )
    )
  else if type == "path" then
    pathFetcher input
  else if type == "file" then
    fileFetcher input
  # Registry indirections must be resolved before this layer; upstream
  # `call-flake.nix` handles those via the lock graph, not via fetchTree.
  else if type == "indirect" then
    throw "cannot polyfill indirect input directly; resolve it to concrete locked attrs first"
  else
    throw "unsupported fetchTree input type: ${type}"
