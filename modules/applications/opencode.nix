{
  pkgs,
  inputs,
  options,
  ...
}:
let
  opencode = inputs.opencode.packages.${pkgs.stdenv.hostPlatform.system}.default;
in
{
  # Works as both a NixOS and a home-manager module.
  # Keys under `config` are chosen lazily to avoid infinite recursion on `options`.
  config =
    if options ? home then
      { home.packages = [ opencode ]; }
    else
      { environment.systemPackages = [ opencode ]; };
}
