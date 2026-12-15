{
  lib,
  appimageTools,
  fetchurl,
}:

# Orca (stablyai/orca): Claude Code / Codex などの CLI エージェントを
# git worktree ごとに並べて動かす Electron 製 IDE。nixpkgs に無いので
# 上流リリースの AppImage を FHS 環境で包む。
# node-pty 等のネイティブモジュールを抱えているので autoPatchelf より
# appimageTools の FHS の方が確実。
# 更新は version を上げて hash を差し替えるだけ (AppImage 名はバージョン無し)。
let
  pname = "orca-ide";
  version = "1.4.310";

  src = fetchurl {
    url = "https://github.com/stablyai/orca/releases/download/v${version}/orca-linux.AppImage";
    hash = "sha256-S8hNwKARQzUdYK8ECdPkrdVAs2T/kPNBwewhOYDOmG8=";
  };

  contents = appimageTools.extract { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;

  # エージェントの worktree 操作に git が要る
  extraPkgs = pkgs: [ pkgs.git ];

  extraInstallCommands = ''
    install -Dm444 ${contents}/orca-ide.desktop $out/share/applications/orca-ide.desktop
    substituteInPlace $out/share/applications/orca-ide.desktop \
      --replace-fail 'Exec=AppRun' 'Exec=orca-ide'
    cp -r ${contents}/usr/share/icons $out/share/
  '';

  meta = {
    description = "IDE for running multiple CLI coding agents side by side in git worktrees";
    homepage = "https://github.com/stablyai/orca";
    downloadPage = "https://github.com/stablyai/orca/releases";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "orca-ide";
  };
}
