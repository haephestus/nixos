# ---------------------------------------------------------------------------
# Hyprland (user session, managed by Home Manager)
#
# Hyprland 0.57+ loads hyprland.lua. This file generates that via HM
# (configType = "lua" + extraConfig). Keep the raw lua below as the source of
# truth for behavior.
#
# GPU layout (PRIME offload — see modules/desktop/nvidia.nix): the Intel
# UHD 630 renders; the GTX 1050 is compute + hosts the only HDMI port.
#
# AQ_DRM_DEVICES tells Hyprland/aquamarine to render on the Intel card and
# attach the NVIDIA output in copy mode when a monitor is plugged into it.
# Paths are the colon-free /dev/dri-gpu-* symlinks (system tmpfiles rule in
# modules/desktop/hyprland.nix) — by-path contains colons, which
# aquamarine treats as list separators. Order matters: first = renderer.
# ---------------------------------------------------------------------------
{
  config,
  pkgs,
  lib,
  ...
}:

let
  # ══════════════════════════════════════════════════════════════════
  #  THEME SWITCH — change this one word, rebuild, everything reskins:
  #    "storm" | "moon" | "night"
  themeName = "storm";

  tokyoNight =
    {
      storm = {
        bg = "24283b";
        base = "1a1b26";
        fg = "c0caf5";
        dim = "565f89";
        blue = "7aa2f7";
        cyan = "7dcfff";
        sel = "343a55";
        warn = "e0af68";
        err = "f7768e";
        gtkTweaks = "storm";
        gtkSuffix = "-Storm";
      };
      moon = {
        bg = "222436";
        base = "1b1d2b";
        fg = "c8d3f5";
        dim = "585e76";
        blue = "8caaee";
        cyan = "7dcfff";
        sel = "2f334d";
        warn = "ffc777";
        err = "ff757f";
        gtkTweaks = "moon";
        gtkSuffix = "-Moon";
      };
      night = {
        bg = "1a1b26";
        base = "16161e";
        fg = "c0caf5";
        dim = "565f89";
        blue = "7aa2f7";
        cyan = "7dcfff";
        sel = "292e42";
        warn = "e0af68";
        err = "f7768e";
        gtkTweaks = "";
        gtkSuffix = "";
      };
    }
    .${themeName};

  tokyonight-gtk-theme = pkgs.stdenv.mkDerivation {
    pname = "tokyonight-gtk-theme-${themeName}";
    version = "unstable-2026";
    src = pkgs.fetchFromGitHub {
      owner = "tokyonight";
      repo = "Tokyonight-GTK-Theme";
      rev = "6c340e058e84c1975a038a8e5d1e384477225dc0";
      hash = "sha256-7H2n9wTaW8Db1RejWK071ITV1j5KIuzfql0Tx9WT6zM=";
    };
    nativeBuildInputs = [
      pkgs.sassc
      pkgs.python3
    ];
    dontBuild = true;
    postPatch = "patchShebangs themes/install.sh";
    installPhase = ''
      runHook preInstall
      mkdir -p $out/share/themes
      cd themes
      ./install.sh -d $out/share/themes -n Tokyonight -c dark -t default ${
        if tokyoNight.gtkTweaks != "" then "--tweaks ${tokyoNight.gtkTweaks}" else ""
      }
      runHook postInstall
    '';
  };
  gtkThemeDir = "Tokyonight-Dark${tokyoNight.gtkSuffix}";

  scrolloverview = pkgs.hyprlandPlugins.mkHyprlandPlugin {
    pluginName = "scrolloverview";
    version = "0-unstable-2026-12-02";
    src = pkgs.fetchFromGitHub {
      owner = "yayuuu";
      repo = "hyprland-scroll-overview";
      rev = "3f8df16649dc13ddf6015003f05c6739704f69d0";
      hash = "sha256-qDglf+W130IiLabvhaz6R0acai5+Wcg3lkxKy26RDZ0=";
    };
    # Workaround: global decoration transform hooks crash on this setup
    # (SIGSEGV in renderDecorationTexture, 0.57.2 + PRIME multi-monitor).
    # Disable decoration hook install; overview still works, decoration
    # transforms in overview are skipped.
    postPatch = ''
      substituteInPlace Window.cpp \
        --replace-fail 'void initDecorationRenderer() {' 'void initDecorationRenderer() { return;'
    '';
    nativeBuildInputs = [ pkgs.pkg-config ];
    dontUseCmakeConfigure = true;
    buildPhase = ''
      runHook preBuild
      make all
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      mkdir -p $out/lib
      cp scrolloverview.so $out/lib/libscrolloverview.so
      runHook postInstall
    '';
    meta.description = "Scrollable overview plugin for Hyprland (niri-like)";
  };

in

{
  wayland.windowManager.hyprland = {
    enable = true;
    systemd.enable = true;
    configType = "lua";
    # System (programs.hyprland) owns the portal/package.
    portalPackage = null;
    # scrolloverview (yayuuu/hyprland-scroll-overview) built against this flake's Hyprland 0.57.2.
    plugins = [ scrolloverview ];

    extraConfig = ''
      hl.env("AQ_DRM_DEVICES", "/dev/dri-gpu-nvidia:/dev/dri-gpu-intel")

      hl.config({
        input = {
          left_handed = false,
        },
        cursor = {
          hide_on_key_press = true,
        },
        general = {
          gaps_in = 6,
          gaps_out = 12,
          border_size = 2,
          layout = "scrolling",
          col = {
            active_border = "rgb(${tokyoNight.blue})",
            inactive_border = "rgb(414868)",
          },
        },
        decoration = {
          rounding = 10,
          active_opacity = 0.95,
          inactive_opacity = 0.85,
          shadow = {
            enabled = true,
            range = 18,
            render_power = 3,
            color = "rgba(${tokyoNight.base}aa)",
          },
          blur = {
            enabled = true,
            size = 6,
            passes = 3,
            vibrancy = 0.17,
            brightness = 0.85,
            noise = 0.02,
          },
        },
        dwindle = {
          preserve_split = true,
        },
        plugin = {
        },
      })

      hl.monitor({ output = "HDMI-A-2", mode = "1366x768@59.79", position = "0x0", scale = "1" })
      hl.monitor({ output = "eDP-1",   mode = "1920x1080@60.01", position = "1366x0", scale = "1" })

      -- All workspaces use scrolling layout (general.layout = "scrolling").

      local mod      = "SUPER"
      local terminal = "ghostty"
      local browser  = "brave"
      local menu     = "rofi -show combi"

      hl.bind(mod .. " + Return", hl.dsp.exec_cmd(terminal))
      hl.bind(mod .. " + B",      hl.dsp.exec_cmd(browser))
      hl.bind(mod .. " + Space",  hl.dsp.exec_cmd(menu))
      hl.bind(mod .. " + Q",      hl.dsp.window.close())
      hl.bind(mod .. " + SHIFT + E", hl.dsp.exit())
      hl.bind(mod .. " + V",      hl.dsp.window.float({ action = "toggle" }))
      hl.bind(mod .. " + P",      hl.dsp.window.pseudo())
      hl.bind(mod .. " + F",      hl.dsp.window.fullscreen())
      hl.bind(mod .. " + M",      hl.dsp.window.fullscreen())

      hl.bind(mod .. " + left",   hl.dsp.focus({ direction = "left" }))
      hl.bind(mod .. " + right",  hl.dsp.focus({ direction = "right" }))
      hl.bind(mod .. " + up",     hl.dsp.focus({ direction = "up" }))
      hl.bind(mod .. " + down",   hl.dsp.focus({ direction = "down" }))
      hl.bind(mod .. " + H",      hl.dsp.focus({ monitor = "l" }))
      hl.bind(mod .. " + L",      hl.dsp.focus({ monitor = "r" }))
      hl.bind(mod .. " + J",      hl.dsp.focus({ direction = "down" }))
      hl.bind(mod .. " + K",      hl.dsp.focus({ direction = "up" }))

      hl.bind(mod .. " + SHIFT + H", hl.dsp.window.swap({ direction = "left" }))
      hl.bind(mod .. " + SHIFT + L", hl.dsp.window.swap({ direction = "right" }))
      hl.bind(mod .. " + SHIFT + K", hl.dsp.window.swap({ direction = "up" }))
      hl.bind(mod .. " + SHIFT + J", hl.dsp.window.swap({ direction = "down" }))

      hl.bind(mod .. " + CTRL + SHIFT + H", hl.dsp.window.move({ direction = "left" }))
      hl.bind(mod .. " + CTRL + SHIFT + L", hl.dsp.window.move({ direction = "right" }))
      hl.bind(mod .. " + CTRL + SHIFT + K", hl.dsp.window.move({ direction = "up" }))
      hl.bind(mod .. " + CTRL + SHIFT + J", hl.dsp.window.move({ direction = "down" }))

      hl.bind(mod .. " + T", hl.dsp.layout("togglesplit"))
      hl.bind(mod .. " + R", hl.dsp.submap("resize"))

      hl.bind(mod .. " + period", hl.dsp.layout("move +col"))
      hl.bind(mod .. " + comma",  hl.dsp.layout("move -col"))
      hl.bind(mod .. " + CTRL + period", hl.dsp.layout("colresize +conf"))
      hl.bind(mod .. " + CTRL + comma",  hl.dsp.layout("colresize -conf"))
      hl.bind(mod .. " + CTRL + H", hl.dsp.layout("swapcol l"))
      hl.bind(mod .. " + CTRL + L", hl.dsp.layout("swapcol r"))
      hl.bind(mod .. " + O", hl.dsp.layout("promote"))

      hl.bind(mod .. " + CTRL + J", hl.dsp.focus({ workspace = "e+1" }))
      hl.bind(mod .. " + CTRL + K", hl.dsp.focus({ workspace = "e-1" }))
      for i = 1, 5 do
        hl.bind(mod .. " + " .. i, hl.dsp.focus({ workspace = i }))
      end
      for i = 1, 5 do
        hl.bind(mod .. " + SHIFT + " .. i, hl.dsp.window.move({ workspace = i }))
      end
      hl.bind(mod .. " + ALT + K", hl.dsp.focus({ workspace = "e+1" }))
      hl.bind(mod .. " + ALT + J", hl.dsp.focus({ workspace = "e-1" }))

      hl.bind(mod .. " + slash",   hl.dsp.exec_cmd("quickshell ipc call keybinds toggle"))
      hl.bind(mod .. " + SHIFT + W", hl.dsp.exec_cmd("waypaper"))
      hl.bind(mod .. " + U",       hl.dsp.exec_cmd(terminal .. " -e btop"))

      hl.bind("Print",         hl.dsp.exec_cmd("hypr-screenshot"))
      hl.bind(mod .. " + SHIFT + S", hl.dsp.exec_cmd("hypr-screenshot region"))
      hl.bind(mod .. " + SHIFT + R", hl.dsp.exec_cmd("hypr-record"))

      hl.bind(mod .. " + TAB", function() hl.plugin.scrolloverview.overview("toggle all") end)
      hl.bind(mod .. " + D",   hl.dsp.exec_cmd("quickshell ipc call dashboard toggle"))
      hl.bind(mod .. " + W",   hl.dsp.exec_cmd("quickshell ipc call wifi toggle"))

      -- bindr equivalent: release trigger
      hl.bind(mod .. " + Super_L", hl.dsp.exec_cmd(menu), { release = true })

      hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
      hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

      hl.on("hyprland.start", function()
        hl.exec_cmd("pgrep -x swww-daemon >/dev/null || swww-daemon &")
        hl.exec_cmd("sleep 0.5 && waypaper --restore")
      end)

      hl.window_rule({
        name = "thunar-rename",
        match = { class = "^(thunar)$", title = "^Rename" },
        float = true,
        center = true,
      })

      hl.define_submap("resize", function()
        hl.bind("right", hl.dsp.window.resize({ x = 30, y = 0, relative = true }), { repeating = true })
        hl.bind("left",  hl.dsp.window.resize({ x = -30, y = 0, relative = true }), { repeating = true })
        hl.bind("up",    hl.dsp.window.resize({ x = 0, y = -30, relative = true }), { repeating = true })
        hl.bind("down",  hl.dsp.window.resize({ x = 0, y = 30, relative = true }), { repeating = true })
        hl.bind("l",     hl.dsp.window.resize({ x = 30, y = 0, relative = true }), { repeating = true })
        hl.bind("h",     hl.dsp.window.resize({ x = -30, y = 0, relative = true }), { repeating = true })
        hl.bind("k",     hl.dsp.window.resize({ x = 0, y = -30, relative = true }), { repeating = true })
        hl.bind("j",     hl.dsp.window.resize({ x = 0, y = 30, relative = true }), { repeating = true })
        hl.bind("escape", hl.dsp.submap("reset"))
        hl.bind("Return", hl.dsp.submap("reset"))
      end)
    '';
  };

  home.pointerCursor = {
    enable = true;
    name = "Bibata-Modern-Classic";
    package = pkgs.bibata-cursors;
    size = 24;
    gtk.enable = true;
  };

  programs.rofi = {
    enable = true;
    package = pkgs.rofi;
    plugins = [ ];
    settings = {
      modi = "combi,drun,power:rofi-power-menu,run,window";
      combi-modes = "drun,power";
      combi-display-format = "{text}";
      show-icons = false;
      drun-display-format = "{name}";
      display-drun = "  Apps";
      display-run = "  Run";
      display-window = "  Windows";
      display-power = "  Power";
      display-combi = "  Apps";
      hover-select = true;
      me-select-entry = "";
      me-accept-entry = "MousePrimary";
    };

    # ── TokyoNight rofi theme ───────────────────────────────────────────────
    theme =
      let
        inherit (config.lib.formats.rasi) mkLiteral;
      in
      {
        "*" = {
          bg = mkLiteral "#${tokyoNight.bg}E6";
          bg-solid = mkLiteral "#${tokyoNight.bg}";
          bg-input = mkLiteral "#${tokyoNight.base}";
          fg = mkLiteral "#${tokyoNight.fg}";
          fg-dim = mkLiteral "#${tokyoNight.dim}";
          accent = mkLiteral "#${tokyoNight.blue}";
          accent-soft = mkLiteral "#${tokyoNight.cyan}";
          selection = mkLiteral "#${tokyoNight.sel}";
          background-color = mkLiteral "transparent";
          text-color = mkLiteral "@fg";
          font = "DaddyTimeMono Nerd Font 13";
        };

        "window" = {
          background-color = mkLiteral "@bg";
          border = mkLiteral "2px";
          border-color = mkLiteral "@accent";
          border-radius = mkLiteral "14px";
          width = mkLiteral "600px";
          padding = mkLiteral "0px";
          location = mkLiteral "center";
        };

        "mainbox" = {
          background-color = mkLiteral "transparent";
          children = map mkLiteral [
            "inputbar"
            "message"
            "listview"
          ];
          spacing = mkLiteral "0px";
        };

        "inputbar" = {
          background-color = mkLiteral "@bg-input";
          padding = mkLiteral "14px 16px";
          spacing = mkLiteral "10px";
          border = mkLiteral "0 0 2px 0";
          border-color = mkLiteral "@accent";
          border-radius = mkLiteral "14px 14px 0 0";
          children = map mkLiteral [
            "prompt"
            "entry"
          ];
        };

        "prompt" = {
          background-color = mkLiteral "transparent";
          text-color = mkLiteral "@accent-soft";
          padding = mkLiteral "2px 0 0 0";
        };

        "entry" = {
          background-color = mkLiteral "transparent";
          text-color = mkLiteral "@fg";
          placeholder = "Search...";
          placeholder-color = mkLiteral "@fg-dim";
          cursor = mkLiteral "text";
        };

        "listview" = {
          background-color = mkLiteral "transparent";
          lines = 8;
          columns = 1;
          fixed-height = false;
          padding = mkLiteral "8px";
          spacing = mkLiteral "4px";
          scrollbar = false;
        };

        "element" = {
          background-color = mkLiteral "transparent";
          padding = mkLiteral "10px 12px";
          spacing = mkLiteral "10px";
          border-radius = mkLiteral "8px";
          cursor = mkLiteral "pointer";
        };

        "element normal.normal" = {
          background-color = mkLiteral "transparent";
          text-color = mkLiteral "@fg";
        };

        "element alternate.normal" = {
          background-color = mkLiteral "transparent";
          text-color = mkLiteral "@fg";
        };

        "element selected.normal" = {
          background-color = mkLiteral "@selection";
          text-color = mkLiteral "@accent-soft";
          border = mkLiteral "0 0 0 3px";
          border-color = mkLiteral "@accent";
        };

        "element-icon" = {
          size = mkLiteral "22px";
          cursor = mkLiteral "inherit";
          background-color = mkLiteral "transparent";
        };

        "element-text" = {
          vertical-align = mkLiteral "0.5";
          cursor = mkLiteral "inherit";
          background-color = mkLiteral "transparent";
          text-color = mkLiteral "inherit";
        };

        "message" = {
          background-color = mkLiteral "transparent";
          padding = mkLiteral "8px";
        };

        "textbox" = {
          background-color = mkLiteral "transparent";
          text-color = mkLiteral "@fg-dim";
          padding = mkLiteral "8px 12px";
        };
      };
  };

  programs.waybar = {
    enable = false;
  };


  services.mako = {
    enable = true;
    settings = {
      background-color = "#${tokyoNight.base}f0";
      text-color = "#${tokyoNight.fg}ff";
      border-color = "#${tokyoNight.blue}ff";
      progress-color = "over #${tokyoNight.cyan}ff";
      border-radius = 10;
      border-size = 2;
      padding = "12";
      margin = "10";
      default-timeout = 5000;
      font = "DepartureMono Nerd Font 11";
      width = 360;
      max-icon-size = 48;
      layer = "overlay";
      anchor = "top-right";

      "urgency=high" = {
        border-color = "#${tokyoNight.err}ff";
        default-timeout = 0;
      };

      "urgency=low" = {
        border-color = "#${tokyoNight.dim}ff";
        default-timeout = 3000;
      };
    };
  };

  services.hyprpolkitagent.enable = true;
  services.cliphist.enable = true;

  # Home Manager installs the quickshell package; systemd owns the session
  # lifecycle. startup starts it, but HM's restartTriggers do not restart
  # services — and home-manager switch does not imply a fresh Hyprland
  # session — so after a config switch the old quickshell keeps running with
  # the old QML. restartIfChanged makes HM restart it on the next switch.
  # xdg.configFile.quickshell below still carries the QML source.
  systemd.user.services.quickshell = {
    Unit = {
      Description = "Quickshell desktop shell";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${pkgs.quickshell}/bin/quickshell";
      Restart = "on-failure";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  home.packages = with pkgs; [
    (writeShellScriptBin "rofi-power-menu" ''
      #!/usr/bin/env bash
      case "''${1:-}" in
        "Shutdown") systemctl poweroff ;;
        "Reboot") systemctl reboot ;;
        "Logout") hyprctl dispatch exit ;;
        "Suspend") systemctl suspend ;;
        "Lock") loginctl lock-session ;;
        *)
          printf "Shutdown\nReboot\nLogout\nSuspend\nLock\n"
          ;;
      esac
    '')
    swww
    rofi
    waypaper
    grim
    slurp
    wl-clipboard
    quickshell
    ffmpeg
    libnotify
    (writeShellScriptBin "hypr-screenshot" ''
      #!/usr/bin/env bash
      # hypr-screenshot — screenshot via grim+slurp, saved + copied to clipboard.
      #   hypr-screenshot           full screen (all monitors)
      #   hypr-screenshot region    drag to select an area
      #   hypr-screenshot window    click a window
      set -euo pipefail
      dir="$HOME/Pictures/Screenshots"
      mkdir -p "$dir"
      file="$dir/screenshot-$(date +%Y-%m-%d_%H-%M-%S).png"
      mode="''${1:-full}"
      case "$mode" in
        region)
          geom="$(${pkgs.slurp}/bin/slurp)" || exit 0
          ${pkgs.grim}/bin/grim -g "$geom" "$file"
          ;;
        window)
          geom="$(${pkgs.slurp}/bin/slurp -w 0)" || exit 0
          ${pkgs.grim}/bin/grim -g "$geom" "$file"
          ;;
        *)
          ${pkgs.grim}/bin/grim "$file"
          ;;
      esac
      ${pkgs.wl-clipboard}/bin/wl-copy < "$file"
      ${pkgs.libnotify}/bin/notify-send -a "Screenshot" -i "$file" "Screenshot saved" "$(basename "$file")"
    '')
    (writeShellScriptBin "hypr-record" ''
      #!/usr/bin/env bash
      # hypr-record — toggle a screen recording (wl-screenrec, no audio).
      # First invocation starts recording; second stops it and notifies.
      # Intended for short, demo-length clips — no mic/system audio.
      set -euo pipefail
      dir="$HOME/Videos/Recordings"
      mkdir -p "$dir"
      if pgrep -x wl-screenrec >/dev/null; then
        pkill -SIGINT -x wl-screenrec
        # wait for the encoder to flush the file
        while pgrep -x wl-screenrec >/dev/null; do sleep 0.2; done
        ${pkgs.libnotify}/bin/notify-send -a "Screen recorder" "Recording saved" "$dir"
      else
        file="$dir/recording-$(date +%Y-%m-%d_%H-%M-%S).mp4"
        ${pkgs.wl-screenrec}/bin/wl-screenrec -f "$file" &
        disown
        ${pkgs.libnotify}/bin/notify-send -a "Screen recorder" "Recording started" "$(basename "$file")"
      fi
    '')
  ];

  gtk = {
    enable = true;
    theme = {
      name = gtkThemeDir;
      package = tokyonight-gtk-theme;
    };
    gtk4.theme = {
      name = gtkThemeDir;
      package = tokyonight-gtk-theme;
    };
    font = {
      name = "DaddyTimeMono Nerd Font";
      package = pkgs.nerd-fonts.daddy-time-mono;
      size = 11;
    };
    iconTheme = {
      name = "Adwaita";
      package = pkgs.adwaita-icon-theme;
    };
    gtk3.extraCss = ''
      .thunar toolbar { padding: 2px; }
      window { background-color: #${tokyoNight.bg}; }
    '';
  };

  xdg.configFile."quickshell" = {
    source = ../quickshell;
    recursive = true;
  };

  home.activation.seedWaypaper = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        if [ ! -f "$HOME/.config/waypaper/config.ini" ]; then
          mkdir -p "$HOME/.config/waypaper"
          cat > "$HOME/.config/waypaper/config.ini" <<'EOF'
    [Settings]
    language = en
    folder = /home/harbinger/Pictures/tokyonight
    backend = swww
    monitors = All
    EOF
        fi
  '';

  dconf.settings."org/gnome/desktop/interface" = {
    color-scheme = "prefer-dark";
    gtk-theme = gtkThemeDir;
  };
}
