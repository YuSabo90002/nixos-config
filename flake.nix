{
  description = "Yuta-PC NixOS configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    flake-parts.url = "github:hercules-ci/flake-parts";
    nixos-unified.url = "github:srid/nixos-unified";

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixvim = {
      # nixpkgs を follows させると nixvim (26.11) と nixpkgs-unstable (26.05) の
      # バージョン不整合警告が出るため、nixvim 同梱の matched nixpkgs を使わせる
      url = "github:nix-community/nixvim";
    };

    astal = {
      url = "github:aylur/astal";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    ags = {
      url = "github:aylur/ags";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
      inputs.astal.follows = "astal";
    };

    llm-agents = {
      url = "github:numtide/llm-agents.nix";
    };

    # 複数コーディングエージェントを1ターミナルで多重化するPTYマルチプレクサ
    herdr = {
      url = "github:ogulcancelik/herdr";
    };

    zen-browser = {
      # 上流が nixos-unstable 前提 (ffmpeg_9 等) なので stable を follows させると
      # 引数不足で eval に失敗する
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    nix-vscode-extensions = {
      url = "github:nix-community/nix-vscode-extensions";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # 自作の日本語入力メソッド (fcitx5 アドオン + master 辞書)。上流 flake を正規ルートで使う。
    # タグ指定なので nix flake update では動かない。上げるときはタグを書き換える。
    # nixpkgs は follows させない: させると sekka.cachix.org のキャッシュが効かず
    # libsekka (Rust) と辞書を手元でビルドすることになる。
    # 開発中のツリーを試すときは
    #   nix run .#activate -- --override-input sekka ~/Documents/sekka-fcitx5/fcitx5-sekka
    sekka.url = "github:YuSabo90002/fcitx5-sekka";

    # 自作の暗黙確定型 IM (fcitx5 アドオン + Mitsume 組み込み)。x86_64-linux 専用。
    # 上流は nixpkgs をコミット固定しているので follows させない (ビルド環境を上流と揃える)。
    fluentim.url = "github:YuSabo90002/fluentim";

    # Meltype (日本語入力)。1.9.0 から上流が flake を提供している。
    # タグ指定なので nix flake update では動かない。上げるときはタグを書き換える。
    # nixpkgs は follows させない: 本体 (.NET NativeAOT)・Mozc・llama.cpp は上流の
    # nixpkgs でビルドされた meltype.cachix.org のものを使う (overlays/default.nix 参照)。
    meltype.url = "github:meltype/Meltype/v1.9.0";

    # グリーター用 (コミットハッシュ固定、nix flake updateで更新されない)
    ags-greeter = {
      url = "github:aylur/ags/bbee2f18939f1ec7ff720e717cf305e73635628f";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
      inputs.astal.follows = "astal-greeter";
    };
    astal-greeter = {
      url = "github:aylur/astal/b7aaf4ce69ebb3c5b1818d524e04b23bc755a97d";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
  };

  outputs = inputs:
    inputs.nixos-unified.lib.mkFlake {
      inherit inputs;
      root = ./.;
    };
}
