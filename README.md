# agyu

Antigravity usage table formatter. Runs `agy -p /usage --output-format json` and formats the output into a readable table.

> **Note:** `agy` must be available in your `PATH` at runtime.

## Quick Start (`nix run` / `nix shell`)

Run directly without installing:

```sh
nix run github:Daniel-42-z/agyu
```

Or open a shell with `agyu` in `PATH`:

```sh
nix shell github:Daniel-42-z/agyu
```

From a local checkout:

```sh
nix run
nix shell
```

## Installation

### Home Manager

Add `agyu` to your flake inputs:

```nix
inputs.agyu.url = "github:Daniel-42-z/agyu";
```

Then add it to `home.packages` directly:

```nix
home.packages = [
  inputs.agyu.packages.${pkgs.stdenv.hostPlatform.system}.default
];
```

Or apply `overlays.default` to `nixpkgs` and install `pkgs.agyu`:

```nix
nixpkgs.overlays = [ inputs.agyu.overlays.default ];

home.packages = [
  pkgs.agyu
];
```

### Cabal

Requires GHC 9.10 (`base ^>=4.20.2.0`):

```sh
cabal build
cabal run
```

Or enter the Nix development shell (includes GHC 9.10, `cabal-install`, and `haskell-language-server`):

```sh
nix develop
```
