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

  # Meltype (日本語入力, fcitx5 アドオン)。上流の overlay は本体ごと手元の nixpkgs
  # (stable) でビルドし直すので Cachix が効かず、.NET の版次第で壊れもする。
  # 本体は上流 flake のビルド済み (meltype.cachix.org) をそのまま使い、fcitx5 と ABI を
  # 揃える必要があるアドオンだけ上流の式を手元の fcitx5 でビルドする。
  (final: _prev: {
    fcitx5-meltype = final.callPackage "${inputs.meltype}/nix/fcitx5-meltype/package.nix" {
      meltype = inputs.meltype.packages.${final.stdenv.hostPlatform.system}.meltype;
    };
  })

  # fluentim (暗黙確定型の自作 IM, fcitx5 アドオン)。上流の overlay で pkgs.fluentim を生やす
  inputs.fluentim.overlays.default

  inputs.llm-agents.overlays.shared-nixpkgs
  inputs.nix-vscode-extensions.overlays.default
]
