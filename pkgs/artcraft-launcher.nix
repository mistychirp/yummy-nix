{ lib
, rustPlatform
, pkg-config
, makeWrapper
, wayland
, libxkbcommon
, libx11
, libxcursor
, libxrandr
, libxi
, libxcb
, vulkan-loader
, libGL
, src
}:

# Built straight from the upstream repo (flake input `craft-launcher`, flake = false).
# winit/wgpu dlopen the windowing + graphics libs at runtime, hence the wrapper.
rustPlatform.buildRustPackage {
  pname = "artcraft-launcher";
  version = "0.2.0";
  inherit src;

  cargoLock.lockFile = "${src}/Cargo.lock";
  cargoLock.outputHashes = {
    "craft-ai-agents-0.1.0" = "sha256-JprxauQkqdnAG5+bcT+oCJw/KTuErwgZ1ZRTwscg2A4=";
    "craft-atomic-0.1.0" = "sha256-ZfvtxtFIJMI/ArgCVHpq2ASaMz/U016ITw3r4d8ipJs=";
    "ecolor-0.37.0" = "sha256-xzgBk6K1X/MZ8WUlIdy+r/0cf1FDkhJJuwQHZX+WY9U=";
    "winit-0.30.13" = "sha256-+67bk7cqhM5VHqROL3PeghmhKJvlPIxhU73ay45vaxw=";
  };
  cargoBuildFlags = [ "-p" "artcraft-launcher" ];
  doCheck = false;

  nativeBuildInputs = [ pkg-config makeWrapper ];

  postPatch = ''
    # importCargoLock vendors locked packages and skips unused Cargo patches.
    for crate in egui_demo_lib egui_inspection egui_system_font_provider; do
      sed -i "/^$crate = { git = /d" Cargo.toml
    done
  '';

  postInstall = ''
    mkdir -p $out/share/icons
    cp -R ${src}/assets/app-icon/hicolor $out/share/icons/
    install -Dm644 ${src}/packaging/linux/ai.storyteller.artcraft-launcher.desktop \
      $out/share/applications/ai.storyteller.artcraft-launcher.desktop

    wrapProgram $out/bin/artcraft-launcher \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [
        wayland libxkbcommon libx11 libxcursor libxrandr libxi libxcb vulkan-loader libGL
      ]}
  '';

  meta = {
    description = "Install, update and open the Craft App Suite";
    homepage = "https://github.com/storytold/craft-launcher";
    license = with lib.licenses; [ mit asl20 ];
    mainProgram = "artcraft-launcher";
    platforms = lib.platforms.linux;
  };
}
