{
  config,
  lib,
  ...
}:

let
  cfg = config.services.cliproxyapi;
  userHome = config.users.users.${cfg.user}.home;
  dataDir = "${userHome}/.config/cliproxyapi";
  configFile = "${dataDir}/config.yaml";
  authDir = "${userHome}/.cli-proxy-api";
in
{
  config = {
    services.cliproxyapi = {
      enable = lib.mkDefault true;
      user = lib.mkDefault "juniorsundar";
      group = lib.mkDefault "users";
    };

    # Expose the CLI on PATH for OAuth logins (-claude-login, -codex-login, etc.) and -tui.
    environment.systemPackages = lib.mkIf cfg.enable [ cfg.package ];

    # Pre-create config and OAuth token directories before systemd mounts
    # WorkingDirectory, BindPaths, and ReadWritePaths under ProtectSystem=strict.
    systemd.tmpfiles.rules = lib.mkIf cfg.enable [
      "d ${dataDir} 0700 ${cfg.user} ${cfg.group} -"
      "d ${authDir} 0700 ${cfg.user} ${cfg.group} -"
    ];

    # Override nixpkgs's declarative /var/lib/cliproxyapi/config.yaml generation
    # so the service reads and writes ~/.config/cliproxyapi/config.yaml directly
    # (keeping API keys out of git and /nix/store).
    systemd.services.cliproxyapi = lib.mkIf cfg.enable {
      preStart = lib.mkForce "";
      unitConfig.ConditionPathExists = configFile;
      serviceConfig = {
        StateDirectory = lib.mkForce "";
        WorkingDirectory = lib.mkForce dataDir;
        ExecStart = lib.mkForce "${lib.getExe cfg.package} -config ${configFile}";
        # Keep /home hidden except for config and OAuth token directories.
        ProtectHome = lib.mkForce "tmpfs";
        BindPaths = [
          dataDir
          authDir
        ];
        ReadWritePaths = [
          dataDir
          authDir
        ];
        # glibc NSS / nscd uses AF_UNIX when cgo DNS resolution is active.
        RestrictAddressFamilies = [ "AF_UNIX" ];
      };
    };
  };
}
