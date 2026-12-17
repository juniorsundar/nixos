{
  lib,
  pkgs,
  ...
}:
let
  searxSettings = (pkgs.formats.yaml { }).generate "searxng-settings.yml" {
    use_default_settings = true;
    search.formats = [
      "html"
      "json"
    ];
    server = {
      bind_address = "127.0.0.1";
      port = 5340;
      secret_key = "some-random-secret";
    };
  };
in
{
  imports = [ ../modules/emacs.nix ];

  home.username = "juniorsundar";
  home.homeDirectory = "/home/juniorsundar";
  home.stateVersion = "25.11";
  home.backupFileExtension = "backup";

  targets.genericLinux = {
    enable = true;
    gpu.nvidia = {
      # Version must match Ubuntu's driver exactly (nvidia-smi).
      enable = true;
      version = "620.73.04";
      sha256 = "sha256-tfLi1dqENbMlOTBAFbib9+si/grsjNaQW3puip+bjxs=";
    };
  };

  home.packages = (import ../../common/cli-packages.nix pkgs) ++ [
    pkgs.obsidian # vault GUI (workhorse has no flatpak; nix keeps it declarative)
  ];

  # The nix CLI lives in the installer's default profile; Ubuntu's
  # /etc/profile.d/nix.sh only adds it for bash login shells, not zsh.
  home.sessionPath = [ "/nix/var/nix/profiles/default/bin" ];

  # HM owns ~/.zshrc and ~/.zprofile (so direnv etc. can hook in); the real config stays in dotfiles.
  # Keep ~/.local/bin inline in both so installers (e.g. Hermes Agent) see it via grep instead of failing on read-only symlinks.
  programs.zsh = {
    enable = true;
    enableCompletion = false; # dotfiles .zshrc runs compinit itself
    envExtra = ''[ -r "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"'';
    profileExtra = ''case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac'';
    initContent = ''
      case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac
      [ -r "$HOME/dotfiles/zsh/.zshrc" ] && source "$HOME/dotfiles/zsh/.zshrc"
    '';
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  # Mirrors the NixOS hosts (common/workstation.nix); ports are left to Ubuntu's firewall.
  services.syncthing = {
    enable = true;
    guiAddress = "0.0.0.0:8384";
  };

  systemd.user.services.searx = {
    Unit = {
      Description = "SearXNG meta search engine";
      After = [ "network-online.target" ];
    };
    Service = {
      Environment = [ "SEARXNG_SETTINGS_PATH=${searxSettings}" ];
      ExecStart = lib.getExe pkgs.searxng;
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "default.target" ];
  };

  programs.home-manager.enable = true;
}
