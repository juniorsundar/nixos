{
  config,
  lib,
  pkgs,
  options,
  ...
}:

let
  isHomeManager = options ? home;
  cfg = config.services.pichamber;
  hmEnvFile = "${config.home.homeDirectory}/.config/pichamber/env";
  version = "1.1.3";

  # The npm tarball ships the prebuilt UI (dist/) but no lockfile, so we keep
  # one next to this module. To bump: extract the new tarball, drop
  # devDependencies/scripts from package.json as in postPatch below, run
  # `npm install --package-lock-only --ignore-scripts`, and copy the lockfile here.
  pichamber = pkgs.buildNpmPackage {
    pname = "pichamber";
    inherit version;

    src = pkgs.fetchurl {
      url = "https://registry.npmjs.org/@pi-chamber/web/-/web-${version}.tgz";
      hash = "sha256-W0AGZmh8/9WnGJ8fyQFROLtA2fd7VT4IewmxcE76q5o=";
    };
    sourceRoot = "package";

    # Runs for the deps fetch too, so the lockfile matches package.json there.
    postPatch = ''
      ${pkgs.jq}/bin/jq 'del(.devDependencies, .scripts)' package.json > package.json.new
      mv package.json.new package.json
      cp ${./pichamber-package-lock.json} package-lock.json
    '';
    npmDepsHash = "sha256-byfFloyCikk/zISnXZweuBw0zVPQGHobQ3ys9uOBFnc=";

    nodejs = pkgs.nodejs_22;
    npmFlags = [ "--ignore-scripts" ]; # node-pty, bun-pty and sherpa-onnx ship Linux prebuilds
    dontNpmBuild = true;

    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    buildInputs = [
      pkgs.stdenv.cc.cc.lib
      pkgs.libxcb # pi-tui X11 clipboard module
    ];
    # bun-pty ships musl builds next to the glibc ones; they are never loaded.
    autoPatchelfIgnoreMissingDeps = [
      "libc.musl-x86_64.so.1"
      "libc.musl-aarch64.so.1"
    ];

    meta = {
      description = "Web workspace for the pi coding agent";
      homepage = "https://github.com/RyderAsKing/PiChamber";
      license = lib.licenses.mit;
      mainProgram = "pichamber";
    };
  };
in
{
  options.services.pichamber = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true; # importing the module is enough to turn it on
      description = "Whether to run the PiChamber server, a web workspace for the pi coding agent.";
    };

    user = lib.mkOption {
      type = lib.types.str;
      default = "juniorsundar";
      description = "User to run as. Its ~/.pi/agent and ~/.config/pichamber hold sessions and credentials.";
    };

    host = lib.mkOption {
      type = lib.types.str;
      default = "0.0.0.0";
      description = "Address to bind.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 32145;
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Open the port in the firewall. PiChamber gives shell access, so prefer a VPN (e.g. tailscale0).";
    };
  };

  # Works as both a NixOS and a home-manager module.
  # Keys under `config` are chosen lazily to avoid infinite recursion on `options`.
  config =
    if isHomeManager then
      lib.mkIf cfg.enable {
        home.packages = [ pichamber ];

        systemd.user.services.pichamber = {
          Unit = {
            Description = "PiChamber - web workspace for the pi coding agent";
            After = [ "network.target" ];
            ConditionPathExists = hmEnvFile;
          };
          Service = {
            WorkingDirectory = config.home.homeDirectory;
            Environment = [
              "NODE_ENV=production"
              "HOME=${config.home.homeDirectory}"
              # bash and git are used by the agent's shell tool, terminal and git features.
              # User/system profiles follow so MCP servers (`uvx`/`npx`) match a login shell.
              "PATH=${
                lib.makeBinPath (
                  with pkgs;
                  [
                    bash
                    coreutils
                    git
                    nodejs_22
                  ]
                )
              }:${config.home.homeDirectory}/.local/bin:${config.home.profileDirectory}/bin:/nix/var/nix/profiles/default/bin:/usr/local/bin:/usr/bin:/bin"
            ];
            # Must stay a string: a Nix path literal would be copied into the world-readable store.
            # Create it yourself (0600, `PICHAMBER_UI_PASSWORD=...`); the unit stays inactive without it.
            # install -d -m 0700 ~/.config/pichamber
            # (umask 077 && printf 'PICHAMBER_UI_PASSWORD=your-password-here\n' > ~/.config/pichamber/env)
            EnvironmentFile = hmEnvFile;
            ExecStart = "${lib.getExe pichamber} serve --foreground --host ${cfg.host} --port ${toString cfg.port}";
            Restart = "on-failure";
            RestartSec = 5;
          };
          Install.WantedBy = [ "default.target" ];
        };
      }
    else
      lib.mkIf cfg.enable {
        environment.systemPackages = [ pichamber ];
        networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall [ cfg.port ];

        systemd.services.pichamber = {
          description = "PiChamber - web workspace for the pi coding agent";
          wantedBy = [ "multi-user.target" ];
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
          # bash and git are used by the agent's shell tool, terminal and git features.
          # The system profile comes last so MCP servers configured with
          # `uvx`/`npx` resolve the same tools a login shell sees (systemd appends /bin).
          path = (with pkgs; [
            bash
            coreutils
            git
            nodejs_22
          ]) ++ [ "/run/current-system/sw" ];
          environment = {
            NODE_ENV = "production";
            HOME = config.users.users.${cfg.user}.home;
          };
          serviceConfig = {
            User = cfg.user;
            WorkingDirectory = config.users.users.${cfg.user}.home;
            # The password comes from PICHAMBER_UI_PASSWORD in the EnvironmentFile.
            ExecStart = "${lib.getExe pichamber} serve --foreground --host ${cfg.host} --port ${toString cfg.port}";
            Restart = "on-failure";
            RestartSec = 5;
            # Must stay a string: a Nix path literal would be copied into the world-readable store.
            # Create it yourself (root:root 0600, `PICHAMBER_UI_PASSWORD=...`); the unit fails to start without it.
            # sudo install -m 0600 -o root -g root /dev/null /etc/pichamber.env
            # sudo sh -c 'echo "PICHAMBER_UI_PASSWORD=your-password-here" > /etc/pichamber.env'
            EnvironmentFile = "/etc/pichamber.env";
          };
        };
      };
}
