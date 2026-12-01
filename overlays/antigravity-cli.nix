final: prev: {
  # nixpkgs lags upstream; bump from https://storage.googleapis.com/antigravity-public/antigravity-cli/latest
  antigravity-cli = prev.antigravity-cli.overrideAttrs (
    old:
    let
      version = "1.5.21";
      wholeVersion = "${version}-6662629461196800";
      base = "https://storage.googleapis.com/antigravity-public/antigravity-cli/${wholeVersion}";
      sources = {
        x86_64-linux = {
          path = "linux-x64/cli_linux_x64.tar.gz";
          hash = "sha256-RcmSrHoIR1/olaT8fLuGX2LYRUAn8vUXSlkCxGIbQms=";
        };
        aarch64-linux = {
          path = "linux-arm/cli_linux_arm64.tar.gz";
          hash = "sha256-4S0bJuDaABCw/hqD9ZNOOjNb4ofNkJEo+B2R7LBHNAA=";
        };
        aarch64-darwin = {
          path = "darwin-arm/cli_mac_arm64.tar.gz";
          hash = "sha256-4WRIokVTGHkHTilZ6wOxgd76JfW45w37Wy16Dp+sE0I=";
        };
      };
      s = sources.${prev.stdenvNoCC.hostPlatform.system};
    in
    {
      inherit version;
      src = prev.fetchurl {
        url = "${base}/${s.path}";
        inherit (s) hash;
      };
      passthru = old.passthru // {
        inherit wholeVersion;
      };
    }
  );
}
