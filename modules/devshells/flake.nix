{
  # define what the flake.nix does
  description = "An experimental devshell for my dev-environments";

  # define the inputs that i will use to define the where to draw the pkgs
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-unstable";
    # Pinned newer nixpkgs for the Thermion/Kuponya Flutter 3.50 shell.
    # Keep the default nixpkgs untouched for the existing Cerebrum shell.
    nixpkgsNew.url = "github:nixos/nixpkgs/2786a2a72088ecf32aea5b3ec52099e6a7cff78f";
  };

  # what i want the pkgs to do
  outputs =
    { self, nixpkgs, nixpkgsNew }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        config = {
          android_sdk.accept_license = true;
          allowUnfree = true;
        };
      };
      pkgsNew = import nixpkgsNew {
        inherit system;
        config = {
          android_sdk.accept_license = true;
          allowUnfree = true;
        };
      };

      # Shared cache root: / is small, /mnt/nixfiles has the room. Shells that
      # write SDK/package caches all get the same location and the same fallback.
      cacheHook = ''
        export DEV_CACHE_ROOT="''${DEV_CACHE_ROOT:-/mnt/nixfiles/dev-cache}"
        if [ ! -d "''${DEV_CACHE_ROOT%/*}" ]; then
          echo "WARNING: ''${DEV_CACHE_ROOT} parent not mounted; using $HOME/.cache/dev-cache"
          export DEV_CACHE_ROOT="$HOME/.cache/dev-cache"
        fi
        mkdir -p "$DEV_CACHE_ROOT"
        # ~/.gradle is bind-mounted to /mnt/nixfiles/home/gradle on this host,
        # so don't override that with a second copy under DEV_CACHE_ROOT.
        export GRADLE_USER_HOME="$HOME/.gradle"
        export PUB_CACHE="$DEV_CACHE_ROOT/pub-cache"
        export npm_config_cache="$DEV_CACHE_ROOT/npm"
        mkdir -p "$PUB_CACHE" "$npm_config_cache"
      '';

      cshells = import ./modules/cshells.nix { inherit pkgs; };
      flutter = import ./modules/flutter.nix { inherit pkgs cacheHook; };
      flutter350 = import ./modules/flutter350.nix { pkgs = pkgsNew; inherit cacheHook; };
      java = import ./modules/java.nix { inherit pkgs cacheHook; };
      py = import ./modules/python.nix { inherit pkgs; };
      jsshells = import ./modules/jsshells.nix { inherit pkgs cacheHook; };
      delphi = import ./modules/delphi.nix { inherit pkgs; };

    in
    {
      devShells = {
        ${system} = {
          # TODO: add a default shell so that direnv stops complaining
          # TODO: shell hooks are not working
          # TODO: define machine learning shell

          # c/cpp development environments
          gcc = cshells.gcc-shell;
          clang = cshells.clang-shell;

          # flutter development environments
          inherit (flutter) flutter;
          inherit (flutter350) flutter350;

          # java development environments
          inherit (java)
            mc_1_20_1 # explicit 1.20.1 (JDK17)
            mc_latest # newer Minecraft (JDK21 default)
            java17 # plain Java 17 + jdtls (nvim/CLI)
            java21 # plain Java 21 + jdtls (nvim/CLI)
            ;
          # delphi development environments
          del = delphi.delphi;

          # python development environments
          inherit (py)
            python
            pyml # machine learning dev env
            pycerebrum # cerebrum dev env
            insight # data science dev env
            fastapi # fastapi dev env
            pyshell # general python shell
            pyfl # flask dev env
            steward # steward dev env
            pulse # pulse (django + neon cli)
            ;

          # javascript developement environments
          inherit (jsshells) nodejs_22 bun;
        };
      };
    };
}
