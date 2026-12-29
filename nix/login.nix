# The login screen of `install.sh --login-screen`, for NixOS, where a script cannot add to SDDM.
# In configuration.nix:
#   imports = [ "${builtins.fetchTarball "https://github.com/schpeterzon/plectrum/archive/main.tar.gz"}/nix/login.nix" ];
#   services.plectrum-login = { enable = true; user = "you"; };
# (or, with flakes, plectrum.nixosModules.login). The user may write one folder with the colours and pictures of their skin.
{ config, lib, pkgs, ... }:
let
  cfg = config.services.plectrum-login;
  theme = pkgs.runCommand "plectrum-login" { } ''
    d=$out/share/sddm/themes/plectrum
    mkdir -p $d
    cp -r --no-preserve=mode ${../sddm/plectrum}/. $d/
    cp -r --no-preserve=mode ${../plasma/shared} $d/shared
    cp ${../fonts/Quicksand-Variable.ttf} $d/shared/fonts/Quicksand-Variable.ttf
    ln -s /var/lib/plectrum/login/theme.conf $d/theme.conf.user
  '';
in
{
  options.services.plectrum-login = {
    enable = lib.mkEnableOption "Plectrum's login screen (for SDDM)";
    user = lib.mkOption {
      type = lib.types.str;
      example = "alice";
      description = "Whose skin the login screen wears.";
    };
  };
  config = lib.mkIf cfg.enable {
    warnings = lib.optional (!config.services.displayManager.sddm.enable) "services.plectrum-login does nothing without services.displayManager.sddm.enable: only SDDM takes themes.";
    environment.systemPackages = [ theme ];
    services.displayManager.sddm.theme = "plectrum";
    systemd.tmpfiles.rules = [ "d /var/lib/plectrum/login 0755 ${cfg.user} root" ];
  };
}
