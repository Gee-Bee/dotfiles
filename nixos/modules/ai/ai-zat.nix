{ pkgs, ... }:

let
  # Prebuilt glibc binary patched for NixOS: cache.nixos.org carries no zat build,
  # and compiling from source runs for a long time on this CPU.
  zat = pkgs.stdenv.mkDerivation {
    pname = "zat";
    version = "0.5.4";
    src = pkgs.fetchurl {
      url = "https://github.com/bglgwyng/zat/releases/download/v0.5.4/zat-x86_64-linux.tar.gz";
      hash = "sha256-gT/Uh8jCdNjpKIYgNCTqGLQOU2qeij05d/4uqglK9PY=";
    };
    # The release tarball is a single file; the default unpacker rejects archives without directories.
    unpackPhase = "tar xzf $src";
    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    # autoPatchelf only links libraries found in buildInputs; libgcc_s.so.1 lives here.
    buildInputs = [ pkgs.stdenv.cc.cc.lib ];
    installPhase = ''
      install -Dm755 zat $out/bin/zat
    '';
  };
in
{
  environment.systemPackages = [ zat ];
}