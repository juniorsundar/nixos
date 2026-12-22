{ pkgs, ... }:
{
  imports = [ ../../common/workstation.nix ];

  networking = {
    networkmanager = {
      enable = true;
      plugins = with pkgs; [
        networkmanager-openconnect
        networkmanager-openvpn
      ];

      # Hand per-link DNS (incl. GlobalProtect's 10.161.10.11/12) to
      # systemd-resolved so it can coexist with Tailscale's split DNS for
      # ts.net instead of fighting over /etc/resolv.conf.
      dns = "systemd-resolved";
    };
    hostName = "juniorsundar-office";
    # wireless.enable = true;
    firewall.trustedInterfaces = [
      "wlp0s20f3"
      "enp37s0u2u1u2"
      "enp86s0u2c2"
    ];
    # firewall.allowedTCPPorts = [ 8080 ];
  };

  # Tailscale registers MagicDNS (ts.net -> 100.100.100.100) with resolved
  # as split DNS on tailscale0; the sidecar keeps --accept-dns=false.
  # Explicit =true because tailscale persists prefs (was previously false).
  services.resolved.enable = true;
  services.tailscale.extraSetFlags = [ "--accept-dns=true" ];

  services = {
    pipewire.wireplumber = {
      enable = true;
      extraConfig."10-bluez"."monitor.bluez.properties" = {
        "override.bluez5.codecs" = [ "sbc" ];
        "bluez5.enable-sbc-xq" = false;
      };
    };

    flatpak.packages = [
      {
        appId = "com.prusa3d.PrusaSlicer";
        origin = "flathub";
      }
    ];
  };

  security.tpm2 = {
    enable = true;
    pkcs11.enable = true;
    tctiEnvironment.enable = true;
  };
  users.users.juniorsundar.extraGroups = [ "tss" ];

  environment.systemPackages = with pkgs; [
    microsoft-edge
    picocom
    slack
    teams-for-linux
    # devcontainer

    usbutils
    cryptsetup
    e2fsprogs
    util-linux

    tpm2-tools
    opensc
    softhsm
  ];

  programs.wireshark = {
    enable = true;
    package = pkgs.wireshark-cli;
  };

  programs.qgroundcontrol = {
    enable = true;
    # GCC 16 + upstream -Werror breaks 4.4.5; drop once nixpkgs fixes it.
    package = pkgs.qgroundcontrol.overrideAttrs (old: {
      env = (old.env or { }) // {
        NIX_CFLAGS_COMPILE = toString [
          (old.env.NIX_CFLAGS_COMPILE or "")
          "-Wno-error=unused-but-set-variable"
        ];
      };
    });
  };

}
