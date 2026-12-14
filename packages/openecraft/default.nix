{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  libGL,
  libxkbcommon,
  wayland,
  libX11,
  libXcursor,
  libXi,
  libXrender,
  libxcb,
  dbus,
  zenity,
}:

# OpenECraft (Rust/egui 製の電気 CAE エディタ)。
# ソースビルドは巨大な Rust ワークスペースなので、上流 CI が作るリリースの
# tar.gz (Debian 12 ビルド, glibc 2.36+) を使う。
#
# バイナリが DT_NEEDED に持つのは libc/libm/libgcc_s だけで、ウインドウ系
# (wayland, xkbcommon, EGL/GL, X11) と dbus は winit/glow/rfd が dlopen する。
# autoPatchelfHook の runtimeDependencies で RPATH に足しておく。
# ファイルダイアログは xdg-desktop-portal が第一候補で、無いと zenity に落ちる。
stdenv.mkDerivation (finalAttrs: {
  pname = "openecraft";
  version = "0.1.5";

  src = fetchurl {
    url = "https://github.com/nilres/OpenECraft/releases/download/v${finalAttrs.version}/OpenECraft-${finalAttrs.version}-linux-x86_64.tar.gz";
    hash = "sha256-d+D/pEVUM3A41LqfiKxEUTg7UGwaNRt9eHk4lttksB4=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = [ (lib.getLib stdenv.cc.cc) ];

  runtimeDependencies = [
    libGL
    libxkbcommon
    wayland
    libX11
    libXcursor
    libXi
    libXrender
    libxcb
    dbus
  ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out
    cp -r bin share $out/

    for prog in openecraft openecraft-parts-manager; do
      wrapProgram $out/bin/$prog --suffix PATH : ${lib.makeBinPath [ zenity ]}
    done

    runHook postInstall
  '';

  meta = {
    description = "Open source electrical CAE editor: schematics, reports and panel layout in 3D";
    homepage = "https://openecraft.org";
    downloadPage = "https://github.com/nilres/OpenECraft/releases";
    changelog = "https://github.com/nilres/OpenECraft/blob/v${finalAttrs.version}/CHANGELOG.md";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    license = with lib.licenses; [
      mit
      asl20
    ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "openecraft";
  };
})
