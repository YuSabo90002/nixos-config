{ inputs }:
[
  (final: _prev: {
    unstable = import inputs.nixpkgs-unstable {
      system = final.stdenv.hostPlatform.system;
      config = {
        allowUnfree = true;
        # unstable で gtk2 が broken 扱いになったが、lutris の FHS 環境が依然 gtk2 を
        # 取り込むため評価が止まる。warn だと評価のたびに警告が出るので ignore。
        # lutris 側が gtk2 を外したら削除する。
        problems.handlers."gtk+".broken = "ignore";
      };
    };
  })

  # Meltype (日本語入力, fcitx5 アドオン)。pkgs/meltype 参照
  (final: _prev: {
    meltype = final.callPackage ../pkgs/meltype { };
  })

  inputs.llm-agents.overlays.shared-nixpkgs
  inputs.nix-vscode-extensions.overlays.default
]
