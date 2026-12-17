# Shared builder for the storytold Craft apps (GridCraft, WordCraft, DeckCraft).
# Not a module: imported by gridcraft.nix, wordcraft.nix and deckcraft.nix.
# Repackages the upstream x86_64 Linux release tarball, which holds the desktop
# app and `<name>-cli` (also the stdio MCP server: `<name>-cli mcp`).
# To bump: change version, then `nix store prefetch-file <url>` for the hash.
{
  pkgs,
  lib,
  name,
  version,
  hash,
  description,
  extraBuildInputs ? [ ],
}:

pkgs.stdenv.mkDerivation {
  pname = name;
  inherit version;

  src = pkgs.fetchurl {
    url = "https://github.com/storytold/${name}/releases/download/v${version}/${name}-${version}-linux-x86_64.tar.gz";
    inherit hash;
  };

  nativeBuildInputs = [ pkgs.autoPatchelfHook ];
  buildInputs = [ pkgs.stdenv.cc.cc.lib ] ++ extraBuildInputs;

  # The egui/winit GUI dlopens these; autoPatchelfHook adds them to the rpath.
  runtimeDependencies = with pkgs; [
    dbus
    fontconfig
    libGL
    libxkbcommon
    vulkan-loader
    wayland
    xorg.libX11
    xorg.libXcursor
    xorg.libXi
    xorg.libxcb
  ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -r bin share $out/
    runHook postInstall
  '';

  meta = {
    inherit description;
    homepage = "https://github.com/storytold/${name}";
    license = with lib.licenses; [
      mit
      asl20
    ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = name;
  };
}
