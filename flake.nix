{
  description = "Junior's Single Source of Truth";

  inputs = {
    # NixOS official package source, using the nixos-24.11 branch here
    # nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.05";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nix-flatpak.url = "github:gmodena/nix-flatpak/"; # unstable branch. Use github:gmodena/nix-flatpak/?ref=<tag> to pin releases.
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      # url = "github:nix-darwin/nix-darwin/nix-darwin-25.05";
      inputs.nixpkgs.follows = "nixpkgs"; # Ensures nix-darwin uses the same nixpkgs
    };
    nix-homebrew.url = "github:zhaofengli/nix-homebrew";
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };

    emacs-overlay = {
      url = "github:nix-community/emacs-overlay?ref=53a80cc7aca5627601d17084e4091ac9b5e5dfd0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    neovim-overlay = {
      url = "github:nix-community/neovim-nightly-overlay?ref=5d889dc832c72a3223e298931a2787edfc58d6b7";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    neomacs = {
      url = "github:eval-exec/neomacs?ref=709b45fdb4988738c4af893d6edf165e3b793fc4";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ghostty.url = "github:ghostty-org/ghostty?ref=5a4fa5eb335133a856d44c4929dfd7c8ca81cf0e";

    homebrew-emacs-plus = {
      url = "github:d12frosted/homebrew-emacs-plus";
      flake = false;
    };

    dms = {
      url = "github:AvengeMedia/DankMaterialShell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    dsearch = {
      url = "github:AvengeMedia/danksearch";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    pi = {
      url = "github:earendil-works/pi";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    opencode = {
      url = "github:anomalyco/opencode?ref=b38527ecc12ee64e279e21dcc8af9fad1a2c258b";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    paseo = {
      url = "github:getpaseo/paseo";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    t3code = {
      url = "github:clementpoiret/t3code-flake";
      # Its runtime tools (codex, git, gh, ...) then match the ones installed system-wide.
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.nixpkgs-unstable.follows = "nixpkgs";
    };

    wezterm.url = "github:wezterm/wezterm?dir=nix";
    forgejo-cli.url = "git+https://codeberg.org/forgejo-contrib/forgejo-cli";
  };

  nixConfig = {
    extra-substituters = [
      "https://nix-community.cachix.org"
      "https://eval-exec.cachix.org"
      "https://nix-wpe-webkit.cachix.org"
    ];
    extra-trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "eval-exec.cachix.org-1:xvopUI7X7+Vt1gaSsWJ0PQFPP66vs8v5iIaz6boxf64="
      "nix-wpe-webkit.cachix.org-1:ItCjHkz1Y5QcwqI9cTGNWHzcox4EqcXqKvOygxpwYHE="
    ];
  };

  outputs =
    {
      self,
      nix-flatpak,
      nixpkgs,
      nix-darwin,
      nix-homebrew,
      home-manager,
      emacs-overlay,
      neovim-overlay,
      ...
    }@inputs:
    let
      # Fetch dotfiles WITH submodules
      dotfiles = fetchGit {
        url = "https://github.com/juniorsundar/dotfiles";
        rev = "03186004a985b32bf2026ea10af9fc46542e6720";
      };

      emacs-mirror-overlay = import ./overlays/emacs-mirror.nix;
      antigravity-cli-overlay = import ./overlays/antigravity-cli.nix;

      # Helper function to create a NixOS system
      mkNixosSystem =
        {
          hostname,
          users,
          system ? "x86_64-linux",
          extraOverlays ? [ ],
          extraModules ? [ ],
        }:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = { inherit inputs; };
          modules = [
            # Common base configuration
            ./common/base-common.nix
            ./common/linux-common.nix

            # Host-specific configuration
            ./hosts/${hostname}/configuration.nix
            ./hosts/${hostname}/hardware.nix

            # Overlays
            (
              { ... }:
              {
                nixpkgs.overlays = extraOverlays;
              }
            )

            # External modules
            nix-flatpak.nixosModules.nix-flatpak
            home-manager.nixosModules.home-manager
            {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                backupFileExtension = "backup";
                extraSpecialArgs = {
                  inherit inputs dotfiles;
                };
                inherit users;
              };
            }
          ]
          ++ extraModules;
        };

      # Helper function to create a nix-darwin system
      mkDarwinSystem =
        {
          hostname,
          users,
          system ? "aarch64-darwin",
          extraOverlays ? [ ],
          extraModules ? [ ],
        }:
        nix-darwin.lib.darwinSystem {
          inherit system;
          specialArgs = {
            flakeSelf = self;
            inherit inputs;
          };
          modules = [
            # Common base configuration
            ./common/base-common.nix
            ./common/mac-common.nix

            # Host-specific configuration
            nix-homebrew.darwinModules.nix-homebrew
            ./hosts/${hostname}/configuration.nix
            ./hosts/${hostname}/homebrew.nix

            # Overlays
            (
              { ... }:
              {
                nixpkgs.overlays = extraOverlays;
              }
            )

            # External modules
            home-manager.darwinModules.home-manager
            {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                backupFileExtension = "backup";
                extraSpecialArgs = {
                  inherit inputs dotfiles;
                };
                inherit users;
              };
            }
          ]
          ++ extraModules;
        };
    in
    {
      # Hostname
      nixosConfigurations = {
        juniorsundar = mkNixosSystem {
          hostname = "juniorsundar";
          users = {
            juniorsundar = import ./users/personal/home.nix;
          };
          extraOverlays = [
            emacs-overlay.overlays.default
            emacs-mirror-overlay
            antigravity-cli-overlay
            neovim-overlay.overlays.default
            inputs.ghostty.overlays.default
          ];
          extraModules = [
            ./modules/applications/deckcraft.nix
            ./modules/applications/gridcraft.nix
            ./modules/applications/opencode.nix
            # ./modules/applications/pi.nix
            ./modules/applications/pichamber.nix
            ./modules/applications/wordcraft.nix
            ./modules/applications/neomacs.nix
            ./modules/desktop-managers/plasma6.nix
            ./modules/hardware/nvidia.nix
            ./modules/services/cliproxyapi.nix
            ./modules/sound/pipewire.nix
            ./modules/virtualisation/docker.nix
          ];
        };

        juniorsundar-laptop = mkNixosSystem {
          hostname = "juniorsundar-laptop";
          users = {
            juniorsundar = import ./users/personal/home.nix;
          };
          extraOverlays = [
            emacs-overlay.overlays.default
            emacs-mirror-overlay
            antigravity-cli-overlay
            neovim-overlay.overlays.default
          ];
          extraModules = [
            ./modules/desktop-managers/plasma6.nix
            ./modules/hardware/fingerprint.nix
            ./modules/sound/pipewire.nix
            ./modules/services/cliproxyapi.nix
            ./modules/applications/opencode.nix
            ./modules/applications/pi.nix
            ./modules/applications/pichamber.nix
            ./modules/virtualisation/docker.nix
          ];
        };

        juniorsundar-office = mkNixosSystem {
          hostname = "juniorsundar-office";
          users = {
            juniorsundar = import ./users/office/home.nix;
          };
          extraOverlays = [
            emacs-overlay.overlays.default
            emacs-mirror-overlay
            antigravity-cli-overlay
            neovim-overlay.overlays.default
          ];
          extraModules = [
            ./modules/applications/deckcraft.nix
            ./modules/applications/gridcraft.nix
            ./modules/applications/opencode.nix
            # ./modules/applications/pi.nix
            ./modules/applications/pichamber.nix
            ./modules/applications/wordcraft.nix
            ./modules/applications/neomacs.nix
            ./modules/desktop-managers/plasma6.nix
            ./modules/functionality/sidecar-tailscale.nix
            ./modules/hardware/dual_graphics.nix
            ./modules/hardware/nvidia.nix
            ./modules/hardware/nxp-mcu-link.nix
            ./modules/printers/kyocera.nix
            ./modules/services/cliproxyapi.nix
            ./modules/sound/pipewire.nix
            ./modules/virtualisation/docker.nix
            ./modules/virtualisation/libvirtd.nix
          ];
        };
      };

      darwinConfigurations."juniorsundar-macbook" = mkDarwinSystem {
        hostname = "juniorsundar-macbook";
        users = {
          juniorsundar = import ./users/personal/mac-home.nix;
        };
        extraOverlays = [
          emacs-overlay.overlays.default
          emacs-mirror-overlay
          antigravity-cli-overlay
        ];
        extraModules = [
          ./users/personal/homebrew.nix
        ];
      };

      # Standalone home-manager for non-NixOS hosts (Ubuntu workhorse).
      homeConfigurations."juniorsundar-workhorse" =
        home-manager.lib.homeManagerConfiguration {
          pkgs = import nixpkgs {
            system = "x86_64-linux";
            overlays = [
              emacs-overlay.overlays.default
              emacs-mirror-overlay
              antigravity-cli-overlay
            ];
            config = {
              allowUnfree = true;
              nvidia.acceptLicense = true;
            };
          };
          extraSpecialArgs = {
            inherit inputs;
          };
          modules = [
            ./users/personal/workhorse-home.nix

            # Extra modules (home-manager modules only, not NixOS ones)
            ./modules/applications/deckcraft.nix
            ./modules/applications/gridcraft.nix
            ./modules/applications/opencode.nix
            ./modules/applications/pi.nix
            ./modules/applications/pichamber.nix
            ./modules/applications/wordcraft.nix
            ./modules/services/cliproxyapi.nix
          ];
        };
    };
}
