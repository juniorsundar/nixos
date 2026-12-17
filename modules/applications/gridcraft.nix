{
  lib,
  pkgs,
  options,
  ...
}:

let
  gridcraft = import ./storytold-common.nix {
    inherit pkgs lib;
    name = "gridcraft";
    version = "0.20.0";
    hash = "sha256-yZC7gRaNUDgqxRlLCcuT20zTeiHM1RfBkPVVf1cjMWU=";
    description = "Spreadsheet app with an MCP server for agents";
  };
in
{
  # Installs the desktop app and `gridcraft-cli`; register `gridcraft-cli mcp` (stdio) with MCP clients yourself.
  # Works as both a NixOS and a home-manager module.
  # Keys under `config` are chosen lazily to avoid infinite recursion on `options`.
  config =
    if options ? home then
      { home.packages = [ gridcraft ]; }
    else
      { environment.systemPackages = [ gridcraft ]; };
}
