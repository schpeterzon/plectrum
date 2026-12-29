{
  description = "Plectrum: a KDE Plasma desktop that looks and feels like osu!'s main menu";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      each = f: nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (system: f nixpkgs.legacyPackages.${system});
    in
    {
      # the typing service (install.sh --taps): services.plectrum-taps = { enable = true; user = "you"; };
      nixosModules.default = import ./nix/taps.nix;
      nixosModules.taps = import ./nix/taps.nix;
      # the login screen (install.sh --login-screen): services.plectrum-login = { enable = true; user = "you"; };
      nixosModules.login = import ./nix/login.nix;
      # Python, mpv and the rest that install.sh builds on NixOS
      packages = each (pkgs: { default = import ./nix/deps.nix { inherit pkgs; }; });
    };
}
