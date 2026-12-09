# The typing service of `install.sh --taps`, for NixOS, where a script cannot add system services.
# In configuration.nix:
#   imports = [ "${builtins.fetchTarball "https://github.com/schpeterzon/plectrum/archive/main.tar.gz"}/nix/taps.nix" ];
#   services.plectrum-taps = { enable = true; user = "you"; };
# (or, with flakes, plectrum.nixosModules.default). It counts key presses and tells your desktop session that one happened,
# and whether it was space, Enter or Backspace; never which letter. The sandbox is the same as in band/plectrum-taps.service.
{ config, lib, pkgs, ... }:
let
  cfg = config.services.plectrum-taps;
in
{
  options.services.plectrum-taps = {
    enable = lib.mkEnableOption "Plectrum's typing service: a hit sound for every key you press, and a combo counter";
    user = lib.mkOption {
      type = lib.types.str;
      example = "alice";
      description = "Whose desktop session hears the taps. Only this user can connect.";
    };
  };
  config = lib.mkIf cfg.enable {
    systemd.services.plectrum-taps = {
      description = "Plectrum key taps (counts presses, never records keys)";
      wantedBy = [ "multi-user.target" ];
      environment.TAP_USER = cfg.user;
      serviceConfig = {
        ExecStart = "${pkgs.python3}/bin/python3 -I ${../band/tapd.py} /run/plectrum-taps/sock";
        DynamicUser = true;
        SupplementaryGroups = [ "input" ];
        RuntimeDirectory = "plectrum-taps";
        RuntimeDirectoryMode = "0755";
        Restart = "on-failure";
        RestartSec = 5;
        # it can read input devices and write one socket, and nothing else
        DevicePolicy = "closed";
        DeviceAllow = [ "char-input r" ];
        PrivateNetwork = true;
        RestrictAddressFamilies = [ "AF_UNIX" ];
        ProtectSystem = "strict";
        ProtectHome = true;
        ProtectProc = "invisible";
        PrivateTmp = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        NoNewPrivileges = true;
        CapabilityBoundingSet = "";
        MemoryDenyWriteExecute = true;
        SystemCallFilter = [ "@system-service" ];
        SystemCallArchitectures = "native";
        LimitCORE = 0;
      };
    };
  };
}
