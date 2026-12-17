{
  lib,
  pkgs,
  options,
  ...
}:

let
  wordcraft = import ./storytold-common.nix {
    inherit pkgs lib;
    name = "wordcraft";
    version = "0.21.0";
    hash = "sha256-wlKKkqGO7Te9GUOTI8+G+2fQUIi1ye+SWlEFwum13ec=";
    description = "Word processor with an MCP server for agents";
  };
in
{
  # Installs the desktop app and `wordcraft-cli`; register `wordcraft-cli mcp` (stdio) with MCP clients yourself.
  # Works as both a NixOS and a home-manager module.
  # Keys under `config` are chosen lazily to avoid infinite recursion on `options`.
  config =
    if options ? home then
      { home.packages = [ wordcraft ]; }
    else
      { environment.systemPackages = [ wordcraft ]; };
}
