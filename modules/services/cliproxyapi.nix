{
  config,
  lib,
  pkgs,
  options,
  ...
}:

let
  isHomeManager = options ? home;
  cfg = config.services.cliproxyapi;
  userHome =
    if isHomeManager then
      config.home.homeDirectory
    else
      config.users.users.${cfg.user}.home;
  dataDir = "${userHome}/.config/cliproxyapi";
  configFile = "${dataDir}/config.yaml";
  authDir = "${userHome}/.cli-proxy-api";
in
{
  # Works as both a NixOS and a home-manager module.
  # Keys under `config` are chosen lazily to avoid infinite recursion on `options`.
  config =
    if isHomeManager then
      {
        # Expose the CLI on PATH for OAuth logins (-claude-login, -codex-login, etc.) and -tui.
        home.packages = [ pkgs.cliproxyapi ];

        # Pre-create config and OAuth token directories before systemd starts the unit.
        home.activation.cliproxyapiDirs = lib.hm.dag.entryBetween [ "reloadSystemd" ] [ "writeBoundary" ] ''
          run ${pkgs.coreutils}/bin/install -d -m 0700 ${lib.escapeShellArg dataDir} ${lib.escapeShellArg authDir}
        '';

        systemd.user.services.cliproxyapi = {
          Unit = {
            Description = "Proxy that provides OpenAI/Gemini/Claude/Codex/Grok compatible API interfaces";
            After = [ "network.target" ];
            ConditionPathExists = configFile;
          };
          Service = {
            Type = "simple";
            WorkingDirectory = dataDir;
            ExecStart = "${lib.getExe pkgs.cliproxyapi} -config ${configFile}";
            Restart = "on-failure";
            RestartSec = 5;
            NoNewPrivileges = true;
            UMask = "0077";
          };
          Install.WantedBy = [ "default.target" ];
        };
      }
    else
      {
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
