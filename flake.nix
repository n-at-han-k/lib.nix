{
  description = "Build directory-tree CLIs in Nix with lib.evalModules (mkDirCli)";

  outputs = { self }: {
    lib = {
      # mkDirCli :: { pkgs, lib ? pkgs.lib } -> (module | [module]) -> derivation
      #
      # Example:
      #   mkDirCli = inputs.lib-nix.lib.mkDirCli { inherit pkgs lib; };
      #   packages.myctl = mkDirCli { name = "myctl"; src = ./commands; };
      mkDirCli =
        { pkgs, lib ? pkgs.lib }:
        import ./mkDirCli.nix { inherit pkgs lib; };

      # The underlying evalModules module, for advanced composition.
      dirCliModule = ./dirCliModule.nix;
    };

    # Convenience form:
    #   packages.myctl = inputs.lib-nix.mkDirCli pkgs { name = "myctl"; src = ./commands; };
    mkDirCli =
      pkgs:
      import ./mkDirCli.nix {
        inherit pkgs;
        lib = pkgs.lib;
      };
  };
}
