{ pkgs, llm-agents, freebuff-cli-src, freebuff-desktop-src, ... }:

let
  version = "unstable";

  freebuff-cli = llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.freebuff.overrideAttrs (_: {
    src = freebuff-cli-src;
    sourceRoot = "source";
    doInstallCheck = false;
  });

  freebuff-desktop-app = pkgs.appimageTools.wrapType2 {
    pname = "freebuff-desktop";
    inherit version;
    src = freebuff-desktop-src;
  };

  freebuff-desktop-extracted = pkgs.appimageTools.extract {
    pname = "freebuff-desktop";
    inherit version;
    src = freebuff-desktop-src;
  };

  freebuff-desktop-icon = pkgs.runCommand "freebuff-desktop-icon" {
    nativeBuildInputs = [ pkgs.findutils pkgs.gnused ];
  } ''
    root=${freebuff-desktop-extracted}
    name=$(sed -n 's/^Icon=//p' "$(find -L "$root" -maxdepth 2 -name '*.desktop' | head -n1)")
    install -Dm644 "$(find -L "$root" -name "$name.png" | head -n1)" \
      $out/share/icons/hicolor/512x512/apps/freebuff-desktop.png
  '';
in
{
  environment.systemPackages = [
    freebuff-cli
    freebuff-desktop-app
    freebuff-desktop-icon
    (pkgs.makeDesktopItem {
      name = "freebuff";
      desktopName = "Freebuff";
      exec = "freebuff-desktop";
      icon = "freebuff-desktop";
      categories = [ "Development" ];
      startupWMClass = "Freebuff";
    })
  ];

  environment.etc."git/gitignore-global".text = ''
    .freebuff/
  '';
}