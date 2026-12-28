{
  pkgs,
}:
# ── Python dev shells ───────────────────────────────────────────────────────
# One module for every Python devshell — collapsed from the former
#
#   * general / web / CLI   → pyshell, pyflask, pyml, pycerebrum (Python 3.13)
#   * Steward-Daemon        → steward (Python 3.13 + FastAPI; AI deps via venv)
#   * nix-ld / GUI-capable  → python, fastapi, insight (Python 3.13)
#
# All shells activate a project venv if one exists. The first of these wins:
#   .venv/bin/activate                 (e.g. Sonar)
#   .env/bin/activate                  (pyshell / pyflask / pyml)
#   .direnv/python-*/bin/activate      (pycerebrum / steward)
# Activation clears PYTHONPATH so the venv is authoritative (see activateVenv).

let
  inherit (pkgs)
    stdenv
    lib
    openssl
    zlib
    ;

  python313 = pkgs.python313;
  libstdcxx = stdenv.cc.cc.lib;

  # General-purpose Python 3.13 base (pyshell / pyflask / pyml / pycerebrum).
  pyBase = with pkgs; [
    zstd
    python313
    libstdcxx
    virtualenv
    playwright-driver.browsers

    python313Packages.pydantic
    python313Packages.requests
    python313Packages.ipython
    python313Packages.typer
    python313Packages.rich
    python313Packages.pip
  ];

  # Steward base: stable FastAPI stack from nixpkgs; the fast-moving AI deps
  # (langchain, ollama, chromadb/lancedb) come from the project venv via pip.
  stewardBase = with pkgs; [
    python313
    libstdcxx
    zstd
    sqlite
    virtualenv
    gcc
    gnumake
    tailwindcss_4

    python313Packages.fastapi
    python313Packages.uvicorn
    python313Packages.pydantic
    python313Packages.httpx
    python313Packages.apscheduler
    python313Packages.python-multipart
    python313Packages.python-dateutil

    python313Packages.typer
    python313Packages.rich
    python313Packages.pip
    python313Packages.watchdog
  ];

  # nix-ld shells (python / fastapi / insight) share this base.
  # Keep the interpreter and the python3xxPackages.* in buildInputs on the SAME
  # minor version. Mixing them (python312 interpreter + python313Packages) puts
  # 3.13 site-packages on PYTHONPATH for a 3.12 interpreter, which is how the
  # "numpy compiled for 3.13" ABI error happens.
  baseBuildInputs = with pkgs; [
    python313
    virtualenv
    python313Packages.pip
    gcc
    gnumake
  ];

  # LD runtime env for binaries that dlopen GUI/browser libs (Playwright,
  # GTK, ALSA, etc.) via nix-ld.
  baseLDenv = {
    NIX_LD = lib.fileContents "${stdenv.cc}/nix-support/dynamic-linker";
    NIX_LD_LIBRARY_PATH = lib.makeLibraryPath [
      # C/C++ runtime
      stdenv.cc.cc.lib # libstdc++, libgcc_s

      # Compression / crypto
      zlib # libz.so.1
      pkgs.zstd # QtCore -> libzstd.so.1
      openssl # QtNetwork TLS (wheels do NOT bundle this)

      # GLib/GTK stack (already in your list)
      pkgs.glib # glib, gobject, gthread
      pkgs.gtk3
      pkgs.pango
      pkgs.cairo

      # Text rendering
      pkgs.fontconfig # QtGui fontconfig integration
      pkgs.freetype # QtGui freetype
      pkgs.harfbuzz
      # Input / keyboard / display
      pkgs.libxkbcommon # provides libxkbcommon + libxkbcommon-x11
      pkgs.wayland # wayland QPA
      pkgs.mesa # libGL / libEGL / libGLESv2
      pkgs.libdrm

      # Network / system services
      pkgs.nss
      pkgs.nspr
      pkgs.atk
      pkgs.at-spi2-atk
      pkgs.at-spi2-core
      pkgs.cups
      pkgs.dbus
      pkgs.expat
      pkgs.alsa-lib

      # X11 (full set, not just the subset you had)
      pkgs.libX11
      pkgs.libXcomposite
      pkgs.libXdamage
      pkgs.libXext
      pkgs.libXfixes
      pkgs.libXi
      pkgs.libglvnd # libGL.so.1 / libEGL.so.1 GL dispatch
      pkgs.libXrandr
      pkgs.libXrender
      pkgs.libXcursor
      pkgs.libSM
      pkgs.libICE
      pkgs.libxcb

      # xcb utilities — Qt 6.5+ hard-requires libxcb-cursor; the rest are
      # dlopened for window management / WM hints / EWMH
      pkgs.xcbutil
      pkgs.xcbutilcursor
      pkgs.xcbutilimage
      pkgs.xcbutilkeysyms
      pkgs.xcbutilrenderutil
      pkgs.xcbutilwm
    ];
  };
  commonShellHook = ''
    echo "Python 3.13 dev shell"

    export NIX_LD_LIBRARY_PATH="$NIX_LD_LIBRARY_PATH"
    export LD_LIBRARY_PATH="$NIX_LD_LIBRARY_PATH:$LD_LIBRARY_PATH"
  '';

  # Activate a project venv if one exists, and make it authoritative.
  #
  # mkShell exports PYTHONPATH pointing at every python3Packages.* store path in
  # buildInputs. Those entries sit *before* the venv's site-packages on sys.path,
  # so without clearing it:
  #   * `pip install` sees nix's copy of a package as already satisfied and
  #     silently installs nothing into the venv, and
  #   * imports resolve to the nix packages, not the venv's.
  # Clearing PYTHONPATH makes the venv behave like a normal venv. Nix packages
  # remain available in shells/projects that do not activate a venv.
  activateVenv = ''
    for _venv in .venv .env .direnv/python-*; do
      if [ -f "$_venv/bin/activate" ]; then
        source "$_venv/bin/activate"
        unset PYTHONPATH
        export PYTHONNOUSERSITE=1
        echo "→ venv: $VIRTUAL_ENV"
        if ! python -c "import ipykernel" >/dev/null 2>&1; then
          echo "⚠  venv has no ipykernel — Jupyter/Molten kernels will hang."
          echo "   fix: env -u PYTHONPATH pip install ipykernel"
        fi
        break
      fi
    done
    unset _venv
  '';
in
{
  # ── General / web / ML / OCR ──────────────────────────────────────────────
  pyshell = pkgs.mkShell {
    name = "pyshell";
    buildInputs = pyBase ++ [ pkgs.python313Packages.watchdog ];
    shellHook = ''
      export LD_LIBRARY_PATH=${libstdcxx}/lib:${pkgs.zstd}/lib:$LD_LIBRARY_PATH
      echo "🐍 General Python 3.13 Dev Shell Loaded"
      ${activateVenv}
    '';
  };

  pyflask = pkgs.mkShell {
    name = "pyflask";
    buildInputs = pyBase ++ [ pkgs.python313Packages.flask ];
    shellHook = ''
      export LD_LIBRARY_PATH=${libstdcxx}/lib:$LD_LIBRARY_PATH
      echo "🌐 Flask Webdev Python Shell Loaded"
      ${activateVenv}
    '';
  };

  pyml = pkgs.mkShell {
    name = "pyml";
    buildInputs =
      pyBase
      ++ (with pkgs; [
        python313Packages.scikit-learn
        python313Packages.statsmodels
        python313Packages.torchvision
        python313Packages.matplotlib
        python313Packages.jupyterlab
        python313Packages.notebook
        python313Packages.opencv4
        python313Packages.pytorch
        python313Packages.seaborn
        python313Packages.pandas
        python313Packages.numpy
        python313Packages.scipy
      ]);
    shellHook = ''
      export LD_LIBRARY_PATH=${libstdcxx}/lib:$LD_LIBRARY_PATH
      echo "🧠 Machine Learning Python Shell Loaded"
      ${activateVenv}
    '';
  };

  pycerebrum = pkgs.mkShell {
    name = "pycerebrum";
    # Python modules + system-level compiled tools (OCR / PyMuPDF).
    buildInputs =
      pyBase
      ++ (with pkgs; [
        python313Packages.pymupdf
        python313Packages.ocrmypdf
        tesseract
        ghostscript
      ]);
    shellHook = ''
      # tesseract pathing + shared libs so PyMuPDF & OCRmyPDF don't crash.
      export LD_LIBRARY_PATH=${libstdcxx}/lib:${pkgs.zstd}/lib:${pkgs.tesseract}/lib:$LD_LIBRARY_PATH
      export TESSDATA_PREFIX="${pkgs.tesseract}/share/tessdata"

      echo "🧠 Cerebrum-Daemon Shell Loaded (with OCR & PyMuPDF capabilities)"
      ${activateVenv}
    '';
  };

  # ── Steward-Daemon ────────────────────────────────────────────────────────
  steward = pkgs.mkShell {
    name = "steward";
    buildInputs = stewardBase;
    shellHook = ''
      export LD_LIBRARY_PATH=${libstdcxx}/lib:${pkgs.zstd}/lib:$LD_LIBRARY_PATH
      echo "🏛️  Steward-Daemon Shell (FastAPI + Ollama/LangChain via venv)"

      # Project venv for the pip-only AI deps (langchain, ollama, chromadb/lancedb).
      if [ ! -d .direnv/python-3.13 ]; then
        echo "→ first run: python -m venv .direnv/python-3.13"
        echo "  then re-enter this shell (venv auto-activates) and: pip install langchain ollama chromadb"
      fi
      ${activateVenv}
    '';
  };

  # ── Pulse (Django + Neon) ────────────────────────────────────────────────
  # Strictly for /mnt/nixfiles/projects/pulse: Python app + Neon CLI.
  # `neon` is a real executable (not a shell alias) so direnv shells can use it.
  pulse =
    let
      neon = pkgs.writeShellScriptBin "neon" ''
        exec ${pkgs.nodejs_22}/bin/npx --yes neon@latest "$@"
      '';
    in
    pkgs.mkShell {
      name = "pulse";
      buildInputs = pyBase ++ [
        pkgs.nodejs_22
        neon
      ];
      shellHook = ''
        export LD_LIBRARY_PATH=${libstdcxx}/lib:${pkgs.zstd}/lib:$LD_LIBRARY_PATH
        echo "🫀 Pulse (Django/Python + Neon CLI) shell loaded"
        ${activateVenv}
      '';
    };

  # ── nix-ld / GUI-capable ──────────────────────────────────────────────────
  python = pkgs.mkShell {
    buildInputs = baseBuildInputs;
    shellHook = commonShellHook + activateVenv;
    inherit (baseLDenv) NIX_LD NIX_LD_LIBRARY_PATH;
  };

  fastapi = pkgs.mkShell {
    buildInputs =
      baseBuildInputs
      ++ (with pkgs; [
        watchman
        postgrest
        postgresql
        virtualenv
        tailwindcss_4
        playwright-driver.browsers

        python313Packages.jinja2
        python313Packages.asyncpg
        python313Packages.fastapi
        python313Packages.slowapi
        python313Packages.playwright
        python313Packages.apscheduler
        python313Packages.fastapi-cli
        python313Packages.itsdangerous
        python313Packages.beautifulsoup4
        python313Packages.python-dateutil
        python313Packages.python-multipart
      ]);
    shellHook =
      commonShellHook
      + activateVenv
      + ''
        export PGDATA=$PWD/.postgres
        export PGHOST=$PWD/.postgres

        export PLAYWRIGHT_BROWSERS_PATH=${pkgs.playwright-driver.browsers}
        export PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS=true
        export PLAYWRIGHT_HOST_PLATFORM_OVERIDE="ubunut-24.04"

        # Create the lock file directory postgres expects.
        mkdir -p $PWD/.postgres/run
        export PGDATA=$PWD/.postgres
        export PGUSER=$(whoami)

        if [ ! -f $PGDATA/PG_VERSION ]; then
          echo "Initializing PostgreSQL..."
          initdb --auth=trust --no-locale --encoding=UTF8
        fi

        pg_ctl status -o "-k $PWD/.postgres/run" || \
        pg_ctl start -o "-k $PWD/.postgres/run -h \"\"" -l $PGDATA/postgres.log

        createdb pixelparty 2>/dev/null || true
      '';
    inherit (baseLDenv) NIX_LD NIX_LD_LIBRARY_PATH;
  };

  insight = pkgs.mkShell {
    buildInputs =
      baseBuildInputs
      ++ (with pkgs; [
        (texliveSmall.withPackages (
          ps: with ps; [
            # Core layout engines used by nbconvert
            adjustbox
            caption
            collectbox
            enumitem
            environ
            eurosym
            etoolbox
            jknapltx
            parskip
            pdfcol
            pgf
            rsfs
            tcolorbox
            titling
            trimspaces
            ucs
            ulem
            upquote

            # Structural LaTeX macro frameworks
            ltxcmds
            infwarerr
            iftex
            kvoptions
            kvsetkeys
            float
            geometry
            amsmath

            # Engine helpers and formatting packages
            fontspec
            unicode-math
            fancyvrb
            grffile
            hyperref
            booktabs
            soul
            ec
          ]
        ))
        pandoc
        pandoc
      ])
      ++ (with pkgs.python313Packages; [
        scikit-learn
        statsmodels
        matplotlib
        virtualenv
        jupyterlab
        ipykernel
        notebook
        jupytext
        seaborn
        pandas
        numpy
        pip
      ]);
    shellHook = commonShellHook + activateVenv;
    inherit (baseLDenv) NIX_LD NIX_LD_LIBRARY_PATH;
  };
}
