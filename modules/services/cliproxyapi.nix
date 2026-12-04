{
  config,
  inputs,
  lib,
  ...
}:

let
  cfg = config.services.cliproxyapi;
  authDir = "${config.users.users.${cfg.user}.home}/.cli-proxy-api";
in
{
  # nixpkgs also ships services/misc/cliproxyapi.nix (declarative settings only);
  # disable it so benjaminkitt/nix-cliproxyapi's module takes precedence.
  disabledModules = [ "services/misc/cliproxyapi.nix" ];

  imports = [
    inputs.cliproxyapi.nixosModules.default
  ];

  config = {
    # Disabling nixpkgs's services/misc/cliproxyapi.nix drops its meta.doc anchors
    # referenced by nixpkgs's redirects.json, which otherwise breaks nixos-manual-html.
    documentation.nixos.checkRedirects = lib.mkDefault false;

    services.cliproxyapi = {
      enable = lib.mkDefault true;
      user = lib.mkDefault "juniorsundar";
      group = lib.mkDefault "users";
      # Keep dataDir at ~/.config/cliproxyapi so upstream reads and seeds
      # ~/.config/cliproxyapi/config.yaml directly (mode 0600, out of git)
      # without symlinking or copying API keys into /nix/store.
      dataDir = lib.mkDefault (
        if cfg.user == "cliproxyapi" then
          "/var/lib/cliproxyapi"
        else
          "${config.users.users.${cfg.user}.home}/.config/cliproxyapi"
      );
    };

    # Expose the CLI on PATH for OAuth logins (-claude-login, -codex-login, etc.) and -tui.
    environment.systemPackages = lib.mkIf cfg.enable [ cfg.package ];

    # Upstream only sets createHome when user == "cliproxyapi", and under
    # ProtectSystem = "strict" ~/.config is read-only. Pre-create both dirs
    # before systemd sets up WorkingDirectory, BindPaths, and ReadWritePaths.
    systemd.tmpfiles.rules = lib.mkIf cfg.enable [
      "d ${cfg.dataDir} 0700 ${cfg.user} ${cfg.group} -"
      "d ${authDir} 0700 ${cfg.user} ${cfg.group} -"
    ];

    # Upstream sets ProtectHome = true, which hides /home completely. Use
    # "tmpfs" + BindPaths so only dataDir and authDir are visible and writable
    # while keeping the rest of /home (e.g. ~/.ssh, ~/.gnupg) hidden.
    systemd.services.cliproxyapi.serviceConfig = lib.mkIf cfg.enable {
      ProtectHome = lib.mkForce "tmpfs";
      BindPaths = [
        cfg.dataDir
        authDir
      ];
      ReadWritePaths = [ authDir ];
    };
  };
}
