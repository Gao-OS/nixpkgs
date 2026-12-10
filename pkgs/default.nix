# GaoOS custom packages
# You can build them using 'nix build .#caddy-with-plugins'
pkgs: {
  backplane-host-agent = pkgs.callPackage ./backplane-host-agent {};
  caddy-with-plugins = pkgs.callPackage ./caddy {};
  pmbootstrap-new = pkgs.callPackage ./pmbootstrap {};
  code-server-latest = pkgs.callPackage ./code-server {};
  openclaw = pkgs.callPackage ./openclaw {};
  secrethub-agent = pkgs.callPackage ./secrethub-agent {};
}
