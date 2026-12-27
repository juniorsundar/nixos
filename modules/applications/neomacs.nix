{
  pkgs,
  inputs,
  options,
  ...
}:
let
  neomacs = inputs.neomacs.packages.${pkgs.stdenv.hostPlatform.system}.default;
in
{
  # Works as both a NixOS and a home-manager module.
  #
  # Neomacs ("NEO Emacs") is a GPU-accelerated Emacs rewrite in Rust (WIP).
  # The package ships `neomacs`/`neomacsclient` plus `emacs`/`emacsclient`
  # compatibility shims. If programs.emacs (GNU Emacs) is enabled alongside,
  # the `emacs` command on PATH may resolve to either one; `neomacs` is
  # unambiguous.
  config =
    if options ? home then
      { home.packages = [ neomacs ]; }
    else
      {
        environment.systemPackages = [ neomacs ];

        # Trust the neomacs Cachix caches system-wide. The default production
        # package enables the `webview` capability, which pulls in WPE WebKit
        # from nix-wpe-webkit; upstream only publishes prebuilt artifacts for
        # it via these caches. Without system-wide trust, `nh os switch .`
        # (which does not pass --accept-flake-config, so the flake nixConfig
        # is ignored) would build WebKit from source for hours.
        # Upstream recommendation: neomacs docs/building.md "NixOS / Nix".
        # cache.nixos.org is already contributed by nixpkgs' own nix module
        # (mkAfter), so it is deliberately not repeated here.
        nix.settings = {
          substituters = [
            "https://eval-exec.cachix.org"
            "https://nix-wpe-webkit.cachix.org"
          ];
          trusted-public-keys = [
            "eval-exec.cachix.org-1:xvopUI7X7+Vt1gaSsWJ0PQFPP66vs8v5iIaz6boxf64="
            "nix-wpe-webkit.cachix.org-1:ItCjHkz1Y5QcwqI9cTGNWHzcox4EqcXqKvOygxpwYHE="
          ];
        };
      };
}