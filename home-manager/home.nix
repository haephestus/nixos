{
  config,
  pkgs,
  lazyvim,
  ...
}:

{
  imports = [
    ../modules/terminal/default.nix
    ../modules/editors/nvim/ide.nix
    ../modules/editors/nvim/tui.nix
    ../modules/editors/jetbrains.nix
    ../modules/ai/opencode.nix
    ../modules/desktop/hyprland/home-config/hyprlang_config.nix
  ];
  # Home Manager needs a bit of information about you and the paths it should
  # manage.
  home = {

    # This value determines the Home Manager release that your configuration is
    # compatible with. This helps avoid breakage when a new Home Manager release
    # introduces backwards incompatible changes.
    #
    # You should not change this value, even if you update Home Manager. If you do
    # want to update the value, then make sure to first check the Home Manager
    # release notes.
    stateVersion = "25.05"; # Please read the comment before changing.
    username = "harbinger";
    homeDirectory = "/home/harbinger";
  };

  nixpkgs.config = {
    allowUnfree = true;
    # jetbrains.idea-oss 2025.3.4 is on nixpkgs' insecure list
    # (NIXPKGS-2026-2269, multiple known CVEs; no patched build in nixpkgs yet).
    # Both names must be permitted: the base IDE is checked when the wrapper
    # instantiates it, and the wrapped output (jetbrains.nix bakes in Minecraft
    # Dev / NBT / IdeaVim via nix-jetbrains-plugins, renamed to
    # idea-oss-with-plugins-2025.3.4) carries the same knownVulnerabilities meta
    # under its own name. The plain name also covers the unwrapped `-f` fallback.
    permittedInsecurePackages = [
      "idea-oss-2025.3.4"
      "idea-oss-with-plugins-2025.3.4"
      "intellij-idea-oss-2025.3.4"
      "intellij-idea-oss-with-plugins-2025.3.4"
    ];
  };

  # NOTE: standalone HM has no backupFileExtension option — backups are
  # CLI-only via `-b backup`. The `rehome` zsh alias includes it.

  # Lets Home Manager manage GTK/dconf settings for apps that use them.
  dconf.enable = true;

  # The home.packages option allows you to install Nix packages into your
  # environment.
  home.packages = with pkgs; [
    # # Adds the 'hello' command to your environment. It prints a friendly
    # # "Hello, world!" when run.
    # pkgs.hello

    # # It is sometimes useful to fine-tune packages, for example, by applying
    # # overrides. You can do that directly here, just don't forget the
    # # parentheses. Maybe you want to install Nerd Fonts with a limited number of
    # # fonts?
    # (pkgs.nerdfonts.override { fonts = [ "FantasqueSansMono" ]; })

    # # You can also create simple shell scripts directly inside your
    # # configuration. For example, this adds a command 'my-hello' to your
    # # environment:
    # (pkgs.writeShellScriptBin "my-hello" ''
    #   echo "Hello, ${config.home.username}!"
    # '')
  ];

  # Home Manager is pretty good at managing dotfiles. The primary way to manage
  # plain files is through 'home.file'.
  home.file = {
    # manage neovim config
    #".config/nvim" = {
    # source = ../dotfiles/nvim;
    #  recursive = true;
    #};

    # # Building this configuration will create a copy of 'dotfiles/screenrc' in
    # # the Nix store. Activating the configuration will then make '~/.screenrc' a
    # # symlink to the Nix store copy.
    # ".screenrc".source = dotfiles/screenrc;

    # # You can also set the file content immediately.
    # ".gradle/gradle.properties".text = ''
    #   org.gradle.console=verbose
    #   org.gradle.daemon.idletimeout=3600000
    # '';
  };

  # Home Manager can also manage your environment variables through
  # 'home.sessionVariables'. These will be explicitly sourced when using a
  # shell provided by Home Manager. If you don't want to manage your shell
  # through Home Manager then you have to manually source 'hm-session-vars.sh'
  # located at either
  #
  #  ~/.nix-profile/etc/profile.d/hm-session-vars.sh
  #
  # or
  #
  #  ~/.local/state/nix/profiles/profile/etc/profile.d/hm-session-vars.sh
  #
  # or
  #
  #  /etc/profiles/per-user/harbinger/etc/profile.d/hm-session-vars.sh
  #
  home.sessionVariables = {
    EDITOR = "nvim";
  };

  services = {
    megasync.enable = true;
  };

  # Let Home Manager install and manage itself.
  programs.home-manager.enable = true;
}
