{ config, lib, pkgs, freebuff-cli-src, freebuff-desktop-src, ... }:

let
  # Labels only; actual versions are pinned via the src URLs in flake.nix.
  version = "unstable";

  # "-baseline" build: T530 (Ivy Bridge) has no AVX2 — the default binary dies with SIGILL
  # (CodebuffAI/freebuff #497, #654, #765, #1288).
  freebuff-cli = pkgs.stdenv.mkDerivation {
    pname = "freebuff-cli";
    inherit version;
    src = freebuff-cli-src;

    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    buildInputs = [ pkgs.stdenv.cc.cc.lib ];
    dontConfigure = true;
    dontBuild = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 freebuff $out/bin/freebuff
      runHook postInstall
    '';

    meta.mainProgram = "freebuff";
  };

  # No AVX2-baseline build of the desktop app exists for Linux upstream
  # (only Windows has one — CodebuffAI/freebuff #949, #983).
  freebuff-desktop = pkgs.appimageTools.wrapType2 {
    pname = "freebuff-desktop";
    inherit version;
    src = freebuff-desktop-src;
  };

  # Parallel accounts: FREEBUFF_DESKTOP_STATE_PATH (a state.json file path) moves
  # auth, project DBs and lock; --user-data-dir gives each profile its own lock/cache.
  # Same extraction wrapType2 uses (same src → same store path); wraps build from it.
  freebuff-desktop-extracted = pkgs.appimageTools.extract {
    pname = "freebuff-desktop";
    inherit version;
    src = freebuff-desktop-src;
  };
  # Icon file name changes between releases; resolve it via the .desktop Icon= key.
  freebuff-desktop-icon = pkgs.runCommand "freebuff-desktop-icon" {} ''
    root=${freebuff-desktop-extracted}
    name=$(sed -n 's/^Icon=//p' "$(find -L "$root" -maxdepth 2 -name '*.desktop' | head -n1)")
    install -Dm644 "$(find -L "$root" -name "$name.png" | head -n1)" \
      $out/share/icons/hicolor/512x512/apps/freebuff-desktop.png
  '';
  # Windows ship no NET_WM_ICON; task switchers fall back to the .desktop entry
  # matched by StartupWMClass (all profiles share WM_CLASS "Freebuff").
  mkFreebuffDesktopItem = { name, desktopName, exec }:
    pkgs.makeDesktopItem {
      inherit name desktopName exec;
      icon = "freebuff-desktop";
      categories = [ "Development" ];
      startupWMClass = "Freebuff";
    };
  # Each profile: a state-isolated wrapper plus its own .desktop entry (wrapType2 ships
  # none, so windows without an entry fall back to the placeholder X icon in task switchers).
  mkFreebuffDesktopProfile = profile: [
    (pkgs.writeShellScriptBin "freebuff-desktop-${profile}" ''
      # Not exported: launch-only, must not leak into agent subprocesses
      FREEBUFF_DESKTOP_STATE_PATH="$HOME/.local/share/freebuff-desktop-${profile}/state.json" \
        exec ${freebuff-desktop}/bin/freebuff-desktop \
          --user-data-dir="$HOME/.local/share/freebuff-desktop-${profile}/electron" "$@"
    '')
    (mkFreebuffDesktopItem {
      name = "freebuff-desktop-${profile}";
      desktopName = "Freebuff (${profile})";
      exec = "freebuff-desktop-${profile}";
    })
  ];
in
{
  # Freebuff reads one user-level instructions file from home: ~/.AGENTS.md wins over
  # ~/.CLAUDE.md (official docs: "Home Directory Instructions").
  systemd.user.tmpfiles.rules = [
    "L+ %h/.AGENTS.md - - - - ${config.repos.dotfiles.flakeDir}/modules/ai/AGENTS.md"
  ];

  environment.systemPackages =
    [
      freebuff-cli
      freebuff-desktop
      # Ships on the shared XDG data path so every .desktop entry resolves its icon.
      freebuff-desktop-icon
      (mkFreebuffDesktopItem {
        name = "freebuff";
        desktopName = "Freebuff";
        exec = "freebuff-desktop";
      })
    ]
    ++ lib.flatten (map mkFreebuffDesktopProfile [ "1" "2" "3" ]);
}
