# What Plectrum needs beyond Plasma, for NixOS. install.sh builds it into ~/.local/share/plectrum/env
# (an out-link, so it stays until you uninstall); nothing goes into your system or your profile.
#   nix-build nix/deps.nix
{ pkgs ? import <nixpkgs> { } }:
let
  python = pkgs.python3.withPackages (p: [ p.numpy p.pygobject3 p.mutagen p.pillow ]);
  # PyGObject finds GLib's typelibs through GI_TYPELIB_PATH, which a plain Python on NixOS does not set,
  # and band/pulse.py opens libpulse-simple by the path in PLECTRUM_LIBPULSE (there is no system library path)
  python3 = pkgs.writeShellScriptBin "python3" ''
    export PLECTRUM_LIBPULSE=${pkgs.libpulseaudio}/lib/libpulse-simple.so.0
    export GI_TYPELIB_PATH=${pkgs.glib.out}/lib/girepository-1.0:${pkgs.gobject-introspection}/lib/girepository-1.0''${GI_TYPELIB_PATH:+:$GI_TYPELIB_PATH}
    exec ${python}/bin/python3 "$@"
  '';
in
pkgs.buildEnv {
  name = "plectrum-deps";
  paths = [
    python3
    pkgs.mpv                    # the music player
    pkgs.pulseaudio             # pactl and paplay (they talk to PipeWire just as well)
    pkgs.xdg-utils              # xdg-open
    pkgs.shared-mime-info       # update-mime-database: double-click an .osk
    pkgs.desktop-file-utils
    pkgs.fontconfig             # fc-cache
    pkgs.libnotify              # notify-send, when `plectrum skin` fails
  ];
  pathsToLink = [ "/bin" ];
}
