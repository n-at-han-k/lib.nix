# Non-flake entry point.
# Usage:
#   let mkDirCli = import (fetchTarball "https://github.com/n-at-han-k/lib.nix/archive/main.tar.gz") { inherit pkgs lib; };
#   in mkDirCli { name = "myctl"; src = ./commands; }
{ pkgs, lib ? pkgs.lib }:
import ./mkDirCli.nix { inherit pkgs lib; }
