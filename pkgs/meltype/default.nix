{ lib
, stdenv
, fetchFromGitHub
, fetchzip
, cmake
, kdePackages
, pkg-config
, autoPatchelfHook
, wrapGAppsHook4
, gobject-introspection
, fcitx5
, gtk4
, graphene
, pango
, python3
, icu
, patchelf
}:

# Meltype (半角/全角 を押さずに日英を打ち分ける日本語入力) の fcitx5 版。
#
# 上流の Linux 配布は .deb/.rpm とビルド済み zip のみ。zip の fcitx5 アドオン
# (meltype.so) は Ubuntu 24.04 の fcitx5 5.1 向けにビルドされているので、
# アドオンだけ同じタグのソース (linux/fcitx5) から nixpkgs の fcitx5 でビルドする。
# 本体 libMeltypeNative.so (C# NativeAOT)・Mozc ヘルパー・Zenzai (llama-server +
# gguf) はソースビルドに .NET / Mozc / llama.cpp のツールチェーンが要るので、
# zip のビルド済みを autoPatchelf で使う。
#
# アドオンは MELTYPE_DIR (コンパイル時定数) から本体を dlopen し、設定画面
# meltype-settings もそこから起動する。本体は Mozc/Zenzai を自身の隣から探す。
let
  version = "1.7.1";

  prebuilt = fetchzip {
    url = "https://github.com/yksr-melt/Meltype/releases/download/v${version}/Meltype-${version}-linux.zip";
    hash = "sha256-MUH8LFc5+KhED/YY7cCE4ircek2ZA5bKJ50BnXLus9Y=";
  };

  python = python3.withPackages (ps: [ ps.pygobject3 ]);
in
stdenv.mkDerivation {
  pname = "meltype";
  inherit version;

  src = fetchFromGitHub {
    owner = "yksr-melt";
    repo = "Meltype";
    rev = "v${version}";
    hash = "sha256-e0mZw46PVMLBzqYVny0MnTJySWoyzUZE7fADjR67lsM=";
  };

  sourceRoot = "source/linux/fcitx5";

  nativeBuildInputs = [
    cmake
    kdePackages.extra-cmake-modules
    pkg-config
    autoPatchelfHook
    patchelf
    wrapGAppsHook4
    gobject-introspection
  ];

  buildInputs = [
    fcitx5
    stdenv.cc.cc.lib # Mozc ヘルパー / llama-server の libstdc++
    gtk4
    graphene
    pango
    python
  ];

  cmakeFlags = [
    "-DMELTYPE_DIR=${placeholder "out"}/lib/meltype"
  ];

  # CMakeLists.txt に install() が無いので手で置く
  installPhase = ''
    runHook preInstall

    dir=$out/lib/meltype
    mkdir -p $dir
    cp -r ${prebuilt}/libMeltypeNative.so ${prebuilt}/mozc ${prebuilt}/zenzai \
      ${prebuilt}/icon.png ${prebuilt}/meltype-settings $dir/
    chmod -R u+w $dir
    chmod +x $dir/meltype-settings $dir/mozc/meltype_mozc_helper $dir/zenzai/llama-server
    patchShebangs $dir/meltype-settings

    install -Dm644 meltype.so $out/lib/fcitx5/meltype.so
    install -Dm644 ../meltype-addon.conf $out/share/fcitx5/addon/meltype.conf
    install -Dm644 ../meltype.conf $out/share/fcitx5/inputmethod/meltype.conf
    substituteInPlace $out/share/fcitx5/inputmethod/meltype.conf --replace-fail '@DIR@' "$dir"

    install -Dm644 ${prebuilt}/ibus-setup-meltype.desktop $out/share/applications/meltype-settings.desktop
    substituteInPlace $out/share/applications/meltype-settings.desktop --replace-fail '@DIR@' "$dir"

    runHook postInstall
  '';

  # 設定画面 (Python + GTK4) に typelib を通す。ELF は autoPatchelf が面倒を見る。
  dontWrapGApps = true;
  #
  # 本体 (.NET NativeAOT) は ICU を NEEDED に持たず、実行時に libicuuc.so.<版> を
  # dlopen で探す。見つからないと fcitx5 ごと FailFast で落ちるので RUNPATH に足す
  # (dlopen は呼び出し元の DT_RUNPATH を見る)。
  postFixup = ''
    wrapGApp $out/lib/meltype/meltype-settings
    patchelf --add-rpath ${lib.getLib icu}/lib $out/lib/meltype/libMeltypeNative.so
  '';

  meta = {
    description = "半角/全角 を押さずに日本語と英語を打ち分ける日本語入力 (fcitx5)";
    homepage = "https://github.com/yksr-melt/Meltype";
    license = lib.licenses.gpl3Plus;
    sourceProvenance = with lib.sourceTypes; [ fromSource binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
  };
}
