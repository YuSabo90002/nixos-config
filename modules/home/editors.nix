{ pkgs, inputs, ... }: {
  imports = [
    inputs.nixvim.homeModules.default
  ];

  programs.nixvim = {
    enable = true;
    defaultEditor = true;

    # nixvim 同梱の matched nixpkgs を明示。home-manager の pkgs (nixpkgs-unstable)
    # と nixvim のバージョンがズレることによる source 警告を抑止する
    nixpkgs.source = inputs.nixvim.inputs.nixpkgs;
    # host/buildPlatform を文字列で明示する。nixvim の HM ラッパーは既定で
    # ホスト(home-manager=26.05)の elaborate 済みプラットフォーム
    # (`pkgs.stdenv.{host,build}Platform`)を継承するが、それを nixvim 同梱
    # nixpkgs(26.11)の lib.systems.elaborate に再投入すると、26.05 由来の属性に残る
    # `linux-kernel`(26.11 で削除済み) で評価エラーになる。文字列を渡せば 26.11 側で
    # 素から elaborate される。
    nixpkgs.hostPlatform = "x86_64-linux";
    nixpkgs.buildPlatform = "x86_64-linux";

    opts = {
      number = true;
      relativenumber = true;
      shiftwidth = 2;
      tabstop = 2;
      expandtab = true;
      termguicolors = true;
      signcolumn = "yes";
      cursorline = true;
      ignorecase = true;
      smartcase = true;
      clipboard = "unnamedplus";
    };

    globals.mapleader = " ";

    # Monokai Pro カラースキーム
    extraPlugins = [ pkgs.vimPlugins.monokai-pro-nvim ];
    extraConfigLuaPre = ''
      require("monokai-pro").setup({
        transparent_background = true,
        filter = "pro",
      })
      vim.cmd("colorscheme monokai-pro")
    '';

    # Treesitter
    plugins.treesitter = {
      enable = true;
      highlight.enable = true;
    };

    # Telescope（ファイル検索・grep）
    plugins.telescope = {
      enable = true;
      keymaps = {
        "<leader>ff" = {
          action = "find_files";
          options.desc = "ファイル検索";
        };
        "<leader>fg" = {
          action = "live_grep";
          options.desc = "テキスト検索";
        };
        "<leader>fb" = {
          action = "buffers";
          options.desc = "バッファ一覧";
        };
      };
    };

    # Oil.nvim（ファイラー）
    plugins.oil = {
      enable = true;
      settings.view_options.show_hidden = true;
    };
    keymaps = [
      {
        key = "-";
        action = "<cmd>Oil<cr>";
        options.desc = "ファイラーを開く";
      }
    ];

    # Nix LSP
    plugins.lsp = {
      enable = true;
      servers.nixd = {
        enable = true;
        settings.formatting.command = [ "nixfmt" ];
      };
    };

    # 補完
    plugins.cmp = {
      enable = true;
      settings = {
        sources = [
          { name = "nvim_lsp"; }
          { name = "path"; }
          { name = "buffer"; }
        ];
        mapping = {
          "<C-n>" = "cmp.mapping.select_next_item()";
          "<C-p>" = "cmp.mapping.select_prev_item()";
          "<CR>" = "cmp.mapping.confirm({ select = true })";
          "<C-Space>" = "cmp.mapping.complete()";
        };
      };
    };

    # Gitsigns
    plugins.gitsigns.enable = true;

    # アイコン
    plugins.web-devicons.enable = true;

    # lualine（ステータスライン）
    plugins.lualine = {
      enable = true;
      settings.options.theme = "monokai-pro";
    };
  };

  # Emacs (お試し)。Wayland ネイティブの pgtk ビルド。パッケージは package.el を
  # 使わず Nix で入れる (init.el 側の use-package は :ensure 無しで読むだけ)。
  programs.emacs = {
    enable = true;
    package = pkgs.emacs-pgtk;
    extraPackages = epkgs: with epkgs; [
      # 全言語の tree-sitter 文法 (nix-ts-mode などが使う)
      treesit-grammars.with-all-grammars
      monokai-pro-theme
      # ミニバッファ補完一式
      vertico
      orderless
      marginalia
      consult
      # バッファ内補完 (eglot の補完候補をポップアップ表示)
      corfu
      nix-ts-mode
      magit
      # 日本語入力 (kiyoka/sekka, MELPA)。自作 IM の fcitx5-sekka とは別物。
      # Emacs 31 からマルチバイト文字列への非 ASCII 文字の aset がエラーになり、
      # かな変換 (sekka-hiragana->katakana 等) で変換が全く効かなくなるので、
      # ベクタで組み立てて concat で文字列に戻すパッチを当てる。上流が直したら外す
      (sekka.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ../../pkgs/emacs-sekka/emacs31-aset.patch ];
      }))
    ];
    extraConfig = ''
      ;;; -*- lexical-binding: t -*-
      ;; 見た目
      (setq inhibit-startup-screen t)
      (menu-bar-mode -1)
      (tool-bar-mode -1)
      (scroll-bar-mode -1)
      (global-display-line-numbers-mode 1)
      (setq display-line-numbers-type 'relative)
      (column-number-mode 1)
      (load-theme 'monokai-pro t)
      ;; 欧文 JetBrains Mono + 和文 BIZ UDゴシック の合成フォント (Rio と同じ)
      (set-face-attribute 'default nil :family "UDEV Gothic NFLG" :height 120)

      ;; 編集の基本
      (setq-default indent-tabs-mode nil
                    tab-width 2)
      (electric-pair-mode 1)
      (savehist-mode 1)
      (recentf-mode 1)
      (save-place-mode 1)
      (global-auto-revert-mode 1)
      ;; バックアップ・自動保存ファイルを作業ディレクトリに散らかさない
      (setq make-backup-files nil
            auto-save-default nil
            create-lockfiles nil)
      ;; init.el は Nix 管理で読み取り専用なので、Customize の書き込み先を逃がす
      (setq custom-file (locate-user-emacs-file "custom.el"))
      (load custom-file 'noerror)

      ;; キーバインドのヒント (Emacs 30+ 組み込み)
      (which-key-mode 1)

      ;; ミニバッファ補完
      (use-package vertico :init (vertico-mode 1))
      (use-package orderless
        :custom
        (completion-styles '(orderless basic))
        (completion-category-overrides '((file (styles partial-completion)))))
      (use-package marginalia :init (marginalia-mode 1))
      (use-package consult
        :bind (("C-x b" . consult-buffer)
               ("C-s" . consult-line)
               ("M-s r" . consult-ripgrep)
               ("M-s f" . consult-fd)))

      ;; バッファ内補完
      (use-package corfu
        :custom (corfu-auto t)
        :init (global-corfu-mode 1))

      ;; Nix + LSP (eglot は組み込み)。nixd は extraPackages で PATH に通す
      (use-package nix-ts-mode
        :mode "\\.nix\\'"
        :hook (nix-ts-mode . eglot-ensure))
      (with-eval-after-load 'eglot
        (add-to-list 'eglot-server-programs '(nix-ts-mode . ("nixd"))))

      (use-package magit :bind ("C-x g" . magit-status))

      ;; Sekka: ローマ字を打って C-j で変換 (Kanji → 漢字、kanji → かんじ)。
      ;; 辞書は初回起動時に ~/.emacs.d/sekka/ へ GitHub から自動ダウンロードされる
      (use-package sekka
        :config (global-sekka-mode 1))
    '';
  };
  # eglot から nixd / nixfmt が見えるようにユーザー PATH に置く
  home.packages = [ pkgs.nixd pkgs.nixfmt ];

  programs.zed-editor = {
    enable = true;
    package = pkgs.unstable.zed-editor;
    extraPackages = [
      pkgs.nixd
      pkgs.nixfmt
      # 拡張が worktree.which("tinymist") で拾えるように PATH にも通す
      pkgs.unstable.tinymist
    ];

    extensions = [
      "nix"
      "typst"
    ];

    userSettings = {
      telemetry = {
        diagnostics = false;
        metrics = false;
      };
      vim_mode = false;
      ui_font_size = 16;
      buffer_font_size = 14;
      buffer_font_family = "JetBrains Mono";
      theme = {
        mode = "dark";
        dark = "One Dark";
        light = "One Light";
      };
      terminal = {
        shell = {
          program = "${pkgs.bashInteractive}/bin/bash";
        };
      };
      languages = {
        Nix = {
          language_servers = [ "nixd" ];
          formatter = {
            external = {
              command = "nixfmt";
              arguments = [ ];
            };
          };
        };
      };
      lsp = {
        nixd = {
          binary = {
            path = "${pkgs.nixd}/bin/nixd";
          };
        };

        # Zed の typst 拡張は tinymist が見つからないと GitHub から prebuilt を
        # ダウンロードするが、これは generic Linux 向けの動的リンク ELF なので
        # NixOS では起動できない (Could not start dynamically linked executable)。
        # 拡張は LspSettings の binary.path を最優先で参照するため、nixpkgs 版を
        # 明示してダウンロード自体を回避する。unstable 側が拡張の要求する
        # バージョンと一致している。
        tinymist = {
          binary = {
            path = "${pkgs.unstable.tinymist}/bin/tinymist";
          };
        };
      };

      # Claude Code Agent (ACP) を NixOS で動かすための逃げ道。
      # registry の ACP アダプタ @agentclientprotocol/claude-agent-acp は既定で
      # @anthropic-ai/claude-agent-sdk 同梱の prebuilt ネイティブ claude バイナリを
      # spawn するが、これは generic Linux 向けの動的リンク ELF で NixOS では起動できず
      # (Could not start dynamically linked executable) 即終了 → exit 127 → 親が
      # stdin に書いて EPIPE → 「Claude Code process exit with code 127」になる。
      # アダプタは CLAUDE_CODE_EXECUTABLE を最優先で参照する (acp-agent.js: claudeCliPath)
      # ため、env で autoPatchelf 済みの Nix 版 claude を指してこれを回避する。
      # VSCode 拡張側の claudeCode.claudeProcessWrapper (下) と同じ対処を Zed 層で行う。
      agent_servers."claude-acp" = {
        type = "registry";
        env.CLAUDE_CODE_EXECUTABLE = "${pkgs.llm-agents.claude-code}/bin/claude";
      };
    };
  };

  programs.vscode = {
    enable = true;
    package = pkgs.unstable.vscode;
    mutableExtensionsDir = false;
    profiles.default = {
      extensions = [
        pkgs.vscode-marketplace.ms-ceintl.vscode-language-pack-ja
        pkgs.vscode-marketplace.anthropic.claude-code
        pkgs.vscode-marketplace.jnoortheen.nix-ide
      ];
      userSettings = {
        "claudeCode.preferredLocation" = "panel";
        "claudeCode.claudeProcessWrapper" = "${pkgs.llm-agents.claude-code}/bin/claude";
        "claudeCode.allowDangerouslySkipPermissions" = true;

        # 統合ターミナルの bash を bashInteractive に固定する。
        # 親プロセス（nushell 等）の PATH を継承して devShell の素 bash を拾うと
        # readline 無しのため PS1 の `\[\]` が崩れるのを防ぐ。
        "terminal.integrated.profiles.linux" = {
          bash = {
            path = "${pkgs.bashInteractive}/bin/bash";
          };
        };
        "terminal.integrated.defaultProfile.linux" = "bash";
      };
    };
  };

  # VSCode (Electron) は XDG_CURRENT_DESKTOP=Hyprland を未知のデスクトップと判定し、
  # 使用するパスワードストアを自動選択できず「OSキーリングを識別できませんでした」
  # 警告を出す。gnome-keyring の Secret Service は起動済みなので、明示的に
  # gnome-libsecret を使うよう argv.json で指定する（home-manager の vscode
  # モジュールは settings.json のみ管理し argv.json は触らないため home.file で管理）。
  home.file.".vscode/argv.json".text = builtins.toJSON {
    "enable-crash-reporter" = true;
    "locale" = "ja";
    "password-store" = "gnome-libsecret";
  };
}
