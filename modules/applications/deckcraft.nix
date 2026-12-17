{
  lib,
  pkgs,
  options,
  ...
}:

let
  deckcraft = import ./storytold-common.nix {
    inherit pkgs lib;
    name = "deckcraft";
    version = "0.20.0";
    hash = "sha256-O6J2y5lLWYqiDfw9MqqjmgJd7qxZrquixVwSCwfZIMg=";
    description = "Presentation app with an MCP server for agents";
    extraBuildInputs = [ pkgs.alsa-lib ]; # slide-show sound
  };
in
{
  # Installs the desktop app and `deckcraft-cli`; register `deckcraft-cli mcp` (stdio) with MCP clients yourself.
  # Works as both a NixOS and a home-manager module.
  # Keys under `config` are chosen lazily to avoid infinite recursion on `options`.
  config =
    if options ? home then
      { home.packages = [ deckcraft ]; }
    else
      { environment.systemPackages = [ deckcraft ]; };
}
