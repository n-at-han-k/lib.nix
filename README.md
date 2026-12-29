# lib.nix

A small Nix library for building directory-tree CLIs with `lib.evalModules`.

It turns a directory of executable scripts into a single CLI command, with:

- strict, type-checked flag schemas
- automatic config merging across multiple Nix modules
- global flag parsing (`--flag value`, `--flag=value`, booleans)
- generated global flag help from option descriptions
- directory walking with `_init`, `_help`, and `_default` hooks

## Flake input

```nix
{
  inputs.lib-nix.url = "github:n-at-han-k/lib.nix";

  outputs = { self, nixpkgs, lib-nix, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      mkDirCli = lib-nix.lib.mkDirCli { inherit pkgs; lib = pkgs.lib; };
    in {
      packages.${system}.myctl = mkDirCli {
        name = "myctl";
        src = ./commands;
        globalFlags = {
          "-n|--namespace" = {
            env = "NAMESPACE";
            default = "default";
            description = "Target Kubernetes namespace";
          };
        };
      };
    };
}
```

You can also pass multiple modules (merged by `evalModules`):

```nix
packages.${system}.myctl = mkDirCli [
  ./base-cli.nix
  ./myctl.nix
];
```

## Without flakes

```nix
let
  lib-nix = fetchTarball "https://github.com/n-at-han-k/lib.nix/archive/main.tar.gz";
  mkDirCli = import lib-nix { inherit pkgs lib; }; # default.nix
in
mkDirCli {
  name = "myctl";
  src = ./commands;
}
```

(You can also import `mkDirCli.nix` / `dirCliModule.nix` directly.)


## Module options

- `name` - executable name
- `src` - command tree directory
- `envPrefix` - env var prefix (defaults to uppercased `name`)
- `globalFlags` - attrset of flag definitions (`flags`, `env`, `type`, `default`, `description`)
- `extraPackages` - runtime packages added to `PATH`

## Command tree conventions

- executable file: dispatched as a subcommand
- directory: walked as a command group
- `_init`: sourced when entering a directory
- `_help`: shown for directory help / `--help`
- `_default`: run when a directory is invoked directly
