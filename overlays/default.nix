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

  # 自作の日本語入力メソッド (sekka)。flake input を src に渡す必要があるので
  # packages/ の autoWire (pkgs.callPackage <dir> { }) には乗らない。
  # overlay にしておくと fcitx5-sekka -> libsekka -> sekka-dict の相互参照が
  # callPackage 任せで解決する。
  (final: _prev: {
    libsekka = final.callPackage ../pkgs/libsekka {
      src = inputs.libsekka;
      version = "0.10.0";
    };
    sekka-dict = final.callPackage ../pkgs/sekka-dict { };
    fcitx5-sekka = final.callPackage ../pkgs/fcitx5-sekka {
      src = inputs.fcitx5-sekka;
      version = "0.10.0";
    };
  })

  # Meltype (日本語入力, fcitx5 アドオン)。pkgs/meltype 参照
  (final: _prev: {
    meltype = final.callPackage ../pkgs/meltype { };
  })

  inputs.llm-agents.overlays.shared-nixpkgs
  inputs.nix-vscode-extensions.overlays.default
]
