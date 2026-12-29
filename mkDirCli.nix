{ pkgs, lib }:

modules:
let
  evaluated = lib.evalModules {
    modules = [
      ./dirCliModule.nix
      { _module.args = { inherit pkgs; }; }
    ] ++ lib.toList modules;
  };
in
evaluated.config.package
