{
  inputs = {
    # Nixppkgs
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # Temporary pin: jetbrains-jdk build is broken on the current nixpkgs rev.
    # Remove after bumping past the breakage. Costs an extra nixpkgs source.
    nixpkgs-jetbrains.url = "github:NixOS/nixpkgs/62e0f05ede1da0d54515d4ea8ce9c733f12d9f08";

    # Security
    sops-nix.url = "github:Mic92/sops-nix";

    # Home-manager
    home-manager.url = "github:nix-community/home-manager/master";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    # lazyvim
    lazyvim.url = "github:pfassina/lazyvim-nix/v15.15.0"; # Pin to v15.13.0

    # JetBrains IDE plugins, Nix-managed (Minecraft Dev, …)
    nix-jetbrains-plugins.url = "github:nix-community/nix-jetbrains-plugins";

  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-jetbrains,
      home-manager,
      lazyvim,
      sops-nix,
      nix-jetbrains-plugins,
      ...
    }:
    let
      lib = nixpkgs.lib;
      system = "x86_64-linux";
      pkgsJetbrains = import nixpkgs-jetbrains {
        inherit system;
        config.allowUnfree = true;
      };
      pkgs = import nixpkgs {
        inherit system;
        config = {
          allowUnfree = true;
          permittedInsecurePackages = [
            "idea-oss-2025.3.4"
            "idea-oss-with-plugins-2025.3.4"
            "intellij-idea-oss-2025.3.4"
            "intellij-idea-oss-with-plugins-2025.3.4"
          ];
        };
        overlays = [
          (final: prev: {
            # nixpkgs package declares 2.8 but source metadata is 2.7.
            waypaper = prev.waypaper.overridePythonAttrs (old: {
              postPatch = (old.postPatch or "") + ''
                substituteInPlace waypaper/__main__.py \
                  --replace-fail '__version__ = "2.7"' '__version__ = "${old.version}"'
              '';
            });

            # jetbrains-jdk is broken on the bumped nixpkgs; use the previous pin.
            jetbrains = prev.jetbrains // {
              jdk = pkgsJetbrains.jetbrains.jdk;
              jdk-21 = pkgsJetbrains.jetbrains.jdk-21;
              jdk-no-jcef = pkgsJetbrains.jetbrains.jdk-no-jcef;
              jdk-no-jcef-17 = pkgsJetbrains.jetbrains.jdk-no-jcef-17;
              jdk-no-jcef-21 = pkgsJetbrains.jetbrains.jdk-no-jcef-21;
              jcef = pkgsJetbrains.jetbrains.jcef;
              jcef-21 = pkgsJetbrains.jetbrains.jcef-21;
            };
          })
        ];
      };
    in
    {
      # Set the backup file extension for home-manager file changes.
      home-manager.backupFileExtension = "backup";
      # nixos configuration entry point
      # 'nixos-rebuild switch --flake .#hosthame'
      nixosConfigurations = {
        harbinger = lib.nixosSystem {
          inherit system;
          # main configuration file
          modules = [
            sops-nix.nixosModules.sops
            ./modules/security/secrets.nix
            ./hosts/laptop/configuration.nix
          ];
        };
      };

      # Stand-alone home-manager entry point
      # run using 'home-manager -f /etc/nixos/home-manager/home.nix switch'
      homeConfigurations = {
        harbinger = home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          # home-manager configuration file
          extraSpecialArgs = {
            lazyvim = lazyvim;
            nix-jetbrains-plugins = nix-jetbrains-plugins;
          };

          modules = [
            lazyvim.homeManagerModules.default
            ./home-manager/home.nix
          ];
        };
      };
    };
}
