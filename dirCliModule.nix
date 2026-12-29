{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config;

  # Submodule defining the schema for each global flag entry
  flagType = lib.types.submodule (
    { name, ... }:
    {
      options = {
        flags = lib.mkOption {
          type = lib.types.str;
          default = name;
          description = "Pipe-separated CLI flags (e.g. '-n|--namespace'). Defaults to the attribute key.";
        };
        env = lib.mkOption {
          type = lib.types.str;
          description = "Environment variable suffix (combined with envPrefix).";
        };
        type = lib.mkOption {
          type = lib.types.enum [
            "value"
            "bool"
          ];
          default = "value";
          description = "Whether the flag consumes a value or acts as a boolean switch.";
        };
        default = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Fallback value exported if not provided on the CLI or in the environment.";
        };
        description = lib.mkOption {
          type = lib.types.str;
          default = "";
          description = "Help description shown when global flags are printed.";
        };
      };
    }
  );

  # 1. Generate default export statements
  defaultExports = lib.concatStringsSep "\n" (
    lib.filter (s: s != "") (
      lib.mapAttrsToList (
        _: f:
        if f.default != null then
          ''export ${cfg.envPrefix}_${f.env}="''${${cfg.envPrefix}_${f.env}:-${f.default}}"''
        else
          ""
      ) cfg.globalFlags
    )
  );

  # 2. Generate bash case arms (supports `--flag val`, `--flag=val`, and booleans)
  flagCases = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (
      _: f:
      let
        equalsPattern = lib.concatMapStringsSep "|" (x: "${x}=*") (lib.splitString "|" f.flags);
      in
      if f.type == "bool" then
        ''${f.flags}) export ${cfg.envPrefix}_${f.env}="1"; shift 1 ;;''
      else
        ''
          ${f.flags})
              if [[ $# -lt 2 ]]; then echo "Error: $1 requires a value" >&2; exit 64; fi
              export ${cfg.envPrefix}_${f.env}="$2"; shift 2 ;;
          ${equalsPattern})
              export ${cfg.envPrefix}_${f.env}="''${1#*=}"; shift 1 ;;
        ''
    ) cfg.globalFlags
  );

  # 3. Generate formatted global flag help text from descriptions
  globalHelpLines = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (
      _: f:
      let
        flagDisplay = builtins.replaceStrings [ "|" ] [ ", " ] f.flags;
        valHint = if f.type == "value" then " <val>" else "";
        defaultHint = if f.default != null then " (default: ${f.default})" else "";
      in
      "  ${flagDisplay}${valHint}  ${f.description}${defaultHint}"
    ) cfg.globalFlags
  );
in
{
  options = {
    name = lib.mkOption {
      type = lib.types.str;
      description = "Name of the generated CLI executable.";
    };

    src = lib.mkOption {
      type = lib.types.either lib.types.path lib.types.str;
      description = "Directory tree containing executable subcommands and _* hooks.";
    };

    envPrefix = lib.mkOption {
      type = lib.types.str;
      default = lib.toUpper (builtins.replaceStrings [ "-" ] [ "_" ] cfg.name);
      defaultText = lib.literalExpression "lib.toUpper config.name";
      description = "Prefix for exported environment variables.";
    };

    globalFlags = lib.mkOption {
      type = lib.types.attrsOf flagType;
      default = { };
      description = "Declarative global flags parsed anywhere on the command line.";
    };

    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = "Runtime dependencies added to PATH for the router and subcommands.";
    };

    package = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      description = "The compiled shell application derivation.";
    };
  };

  config.package = pkgs.writeShellApplication {
    inherit (cfg) name;

    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
    ] ++ cfg.extraPackages;

    text = ''
      p="${cfg.src}"
      args=()

      ${defaultExports}

      # 1. Extract declarative global flags anywhere in the command line
      while [[ $# -gt 0 ]]; do
          case "$1" in
              --) shift; args+=("$@"); break ;;
              ${flagCases}
              *) args+=("$1"); shift ;;
          esac
      done
      set -- "''${args[@]}"

      list_cmds() {
          for f in "$1"/*; do
              [ -e "$f" ] || continue
              b=$(basename "$f")
              case "$b" in _*) continue ;; esac
              echo "$b"
          done
      }

      print_global_help() {
          ${lib.optionalString (cfg.globalFlags != { }) ''
            echo ""
            echo "Global Flags:"
            cat << 'EOF'
            ${globalHelpLines}
            EOF
          ''}${lib.optionalString (cfg.globalFlags == { }) ":"}
      }

      run_init() {
          if [[ -f "$1/_init" ]]; then
              # shellcheck disable=SC1091
              source "$1/_init"
          fi
      }

      run_init "$p"

      # 2. Walk the nested directory tree
      for a in "$@"; do
          [[ "$a" == -* ]] && break
          if [[ -f "$p/$a" && -x "$p/$a" ]]; then
              "$p/$a" "''${@:2}"
              code=$?
              [[ $code -eq 64 ]] && list_cmds "$p"
              exit $code
          elif [[ -d "$p/$a" ]]; then
              p="$p/$a"
              shift
              run_init "$p"
          else
              break
          fi
      done

      # 3. Directory endpoint: check --help first, then _default, then _help
      if [[ -d "$p" ]]; then
          has_help=false
          for arg in "$@"; do [[ "$arg" == "-h" || "$arg" == "--help" ]] && has_help=true; done

          if [[ "$has_help" == true || ! -x "$p/_default" ]]; then
              if [[ -x "$p/_help" ]]; then
                  "$p/_help" "$@"
                  print_global_help
                  exit 0
              fi
              list_cmds "$p"
              print_global_help
              [[ "$has_help" == true ]] && exit 0 || exit 64
          fi

          "$p/_default" "$@"
          code=$?
          [[ $code -eq 64 ]] && list_cmds "$p"
          exit $code
      fi

      echo "Error: unknown command '$1'" >&2
      exit 1
    '';
  };
}
