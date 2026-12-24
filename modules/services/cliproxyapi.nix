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
  secretsFile = "${dataDir}/secrets.yaml";
  authDir = "${userHome}/.cli-proxy-api";

  yamlFormat = pkgs.formats.yaml { };

  # Non-secret base configuration synced declaratively across hosts.
  # Machine-local secrets (access.api-keys, management.secret-key, plugin api-keys,
  # server.server-id, etc.) live in ~/.config/cliproxyapi/secrets.yaml (0600) and
  # are merged on top at runtime so secrets never enter git or /nix/store.
  baseConfig = yamlFormat.generate "cliproxyapi-base.yaml" {
    config-version = 8;
    server = {
      port = 8317;
      response-compression = {
        enabled = true;
        min-bytes = 1024;
      };
      kv-store.disabled = false;
    };
    routing = {
      strategy = "round-robin";
      session-affinity = false;
      session-affinity-ttl = "1h";
      session-affinity-subagents = true;
      session-affinity-rebind-on = "any";
      force-model-prefix = false;
      cooldown = {
        disable-cooling = false;
        save-cooldown-status = false;
        # -1 disables the 60s transient-error cooldown blackout on single-account providers.
        transient-error-cooldown-seconds = -1;
      };
      retry = {
        request-retry = 3;
        max-retry-credentials = 0;
        max-retry-interval = 30;
      };
    };
    plugins = {
      enabled = true;
      dir = "plugins";
      configs.opencode-go-cliproxyapi.enabled = true;
    };
    observability.logs.error-logs-max-files = 10;
    upstream = {
      claude.session-date-pin-days = 7;
      codex = {
        websocket-compression = true;
        upstream-request-compression-min-bytes = 1024;
      };
    };
    management = {
      allow-remote = false;
      disable-control-panel = false;
      panel-github-repository = "https://github.com/router-for-me/Cli-Proxy-API-Management-Center";
    };
    oauth = {
      auth-dir = authDir;
      providers = {
        antigravity.antigravity-credits = true;
        aistudio.ws-auth = true;
        codex.signin-with-chatgpt-identifier = "CLIProxyAPI";
      };
    };
  };

  renderConfig = pkgs.writeShellScript "render-cliproxyapi-config" ''
    set -euo pipefail
    export PATH="${lib.makeBinPath [ pkgs.coreutils pkgs.yq-go ]}"

    data_dir=${lib.escapeShellArg dataDir}
    config_file=${lib.escapeShellArg configFile}
    secrets_file=${lib.escapeShellArg secretsFile}
    base_config=${lib.escapeShellArg "${baseConfig}"}

    mkdir -p "$data_dir"
    chmod 0700 "$data_dir"

    # One-time migration for hosts that already have a live config.yaml but no secrets.yaml yet.
    if [ ! -f "$secrets_file" ] && [ -s "$config_file" ]; then
      cp -p "$config_file" "$config_file.pre-nix.bak"
      chmod 0600 "$config_file.pre-nix.bak"

      tmp_secrets="$(mktemp "$data_dir/.secrets.yaml.XXXXXX")"
      yq eval '
        . as $r |
        {} |
        (if ($r.server.server-id // "") != "" then .server.server-id = $r.server.server-id else . end) |
        (if ($r.server.github-token // "") != "" then .server.github-token = $r.server.github-token else . end) |
        (if ($r.server.tls.enable // false) == true or ($r.server.tls.cert // "") != "" or ($r.server.tls.key // "") != "" then .server.tls = $r.server.tls else . end) |
        (if ($r.access.api-keys // [] | length) > 0 then .access.api-keys = $r.access.api-keys else . end) |
        (if ($r.management.secret-key // "") != "" then .management.secret-key = $r.management.secret-key else . end) |
        (if ($r.api-keys // null) != null then .api-keys = $r.api-keys else . end) |
        (
          ($r.plugins.configs // {} | with_entries(select(.value | has("api-keys")) | .value = {"api-keys": .value.api-keys})) as $pk |
          if ($pk | length) > 0 then .plugins.configs = $pk else . end
        )
      ' "$config_file" > "$tmp_secrets"
      chmod 0600 "$tmp_secrets"
      mv -f "$tmp_secrets" "$secrets_file"
    fi

    tmp_runtime="$(mktemp "$data_dir/.runtime.yaml.XXXXXX")"
    tmp_config="$(mktemp "$data_dir/.config.yaml.XXXXXX")"
    trap 'rm -f "$tmp_runtime" "$tmp_config"' EXIT

    merge_files=()

    # Preserve runtime-managed state (server-id and plugin store metadata) from the live config.
    if [ -s "$config_file" ]; then
      yq eval '
        . as $r |
        {} |
        (if ($r.server.server-id // "") != "" then .server.server-id = $r.server.server-id else . end) |
        (
          ($r.plugins.configs // {} | with_entries(select(.value | has("store")) | .value = {"store": .value.store})) as $ps |
          if ($ps | length) > 0 then .plugins.configs = $ps else . end
        )
      ' "$config_file" > "$tmp_runtime"
      if [ -s "$tmp_runtime" ]; then
        merge_files+=("$tmp_runtime")
      fi
    fi

    merge_files+=("$base_config")

    if [ -s "$secrets_file" ]; then
      merge_files+=("$secrets_file")
    fi

    yq eval-all '. as $item ireduce ({}; . * ($item // {}))' "''${merge_files[@]}" > "$tmp_config"
    chmod 0600 "$tmp_config"
    mv -f "$tmp_config" "$config_file"
  '';
in
{
  # Works as both a NixOS and a home-manager module.
  # Keys under `config` are chosen lazily to avoid infinite recursion on `options`.
  config =
    if isHomeManager then
      {
        # Expose the CLI on PATH for OAuth logins (-claude-login, -codex-login, etc.) and -tui.
        home.packages = [ pkgs.cliproxyapi ];

        # Pre-create config/auth directories and render config.yaml before systemd starts the unit.
        home.activation.cliproxyapiDirs = lib.hm.dag.entryBetween [ "reloadSystemd" ] [ "writeBoundary" ] ''
          run ${pkgs.coreutils}/bin/install -d -m 0700 ${lib.escapeShellArg dataDir} ${lib.escapeShellArg authDir}
          run ${renderConfig}
        '';

        systemd.user.services.cliproxyapi = {
          Unit = {
            Description = "Proxy that provides OpenAI/Gemini/Claude/Codex/Grok compatible API interfaces";
            After = [ "network.target" ];
          };
          Service = {
            Type = "simple";
            WorkingDirectory = dataDir;
            ExecStartPre = "${renderConfig}";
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
        # so preStart merges our Nix base config with ~/.config/cliproxyapi/secrets.yaml
        # into a writable ~/.config/cliproxyapi/config.yaml (keeping secrets out of git and /nix/store).
        systemd.services.cliproxyapi = lib.mkIf cfg.enable {
          preStart = lib.mkForce "${renderConfig}";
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
