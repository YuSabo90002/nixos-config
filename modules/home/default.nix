{ pkgs, inputs, config, lib, osConfig, ... }:
let
  # AGS に主モニターのコネクタ名を渡す (ags/app.tsx の MAIN_MONITOR)。
  primaryMonitor = (lib.head (lib.filter (m: m.primary) osConfig.my.monitors)).output;

  inherit (inputs.self.packages.${pkgs.stdenv.hostPlatform.system})
    claude-code-seccomp
    gsd-pi
    ;

  # unfree のため autoWire に乗らず pkgs/ 側に置いてある (pkgs/README.md 参照)
  moshi-hook = pkgs.callPackage ../../pkgs/moshi-hook { };

  # Discord 1.0.171 は旧モジュールアップデータが無くなり、build_info.json に
  # disableUpdater + localModulesRoot が無いと同梱モジュールを読まず
  # "Cannot find module 'discord_desktop_core'" で起動しない。
  # nixpkgs #596428 (2026-12-02 master マージ) と同じ修正を当てる。
  # 上流修正が届いたら自動で素の unstable.discord に戻り、評価時に削除を促す警告を出す。
  discordFixedUpstream = lib.hasInfix "localModulesRoot"
    (pkgs.unstable.discord.unwrappedDiscord.postInstall or "");
  discord = if discordFixedUpstream then
    lib.warn "modules/home/default.nix: Discord の build_info.json 修正が nixpkgs に入ったので discord の override を削除してよい"
      pkgs.unstable.discord
  else pkgs.unstable.discord.override {
    unwrappedDiscord = pkgs.unstable.discord.unwrappedDiscord.overrideAttrs (old: {
      nativeBuildInputs = old.nativeBuildInputs ++ [ pkgs.jq ];
      postInstall = (old.postInstall or "") + ''
        for app in $out/opt/*/; do
          jq --arg root "''${app}modules" '. + { disableUpdater: true, localModulesRoot: $root }' \
            "$app/resources/build_info.json" > build_info.json
          install -m444 build_info.json "$app/resources/build_info.json"
        done
      '';
    });
  };
in {
  imports = [
    inputs.ags.homeManagerModules.default
    ./hyprland.nix
    ./xdg.nix
    ./shell.nix
    ./terminal.nix
    ./editors.nix
    ./tmux.nix
    ./music
  ];

  home = {
    username = "yuta";
    homeDirectory = "/home/yuta";
    # system.stateVersion と同様、ホームを最初に作った版に固定する値。
    # ホストごとに違うので mkDefault で上書き可能にする。
    stateVersion = lib.mkDefault "25.11";
  };

  home.packages = with pkgs; [
    inputs.zen-browser.packages.${pkgs.stdenv.hostPlatform.system}.twilight
    chromium
    ripgrep
    fd
    jq
    # btop の GPU 表示は librocm_smi64 / libnvidia-ml を dlopen で探すが、既定ビルドは
    # RPATH にどちらも無いので GPU が検出されない。GPU ベンダーに合わせた派生を使う。
    (if lib.elem "nvidia" osConfig.services.xserver.videoDrivers then btop-cuda else btop-rocm)
    grim
    slurp
    wl-clipboard

    llm-agents.claude-code
    llm-agents.claude-desktop
    inputs.herdr.packages.${pkgs.stdenv.hostPlatform.system}.default
    # Moshi (iOS ターミナル) のホスト側ヘルパー。クライアントが SSH 越しに
    # `command -v moshi-hook` で存在確認するので PATH に居る必要がある。
    moshi-hook
    # GSD Pi。FHS 環境内で XDG data 配下に npm install して動く (packages/gsd-pi 参照)
    gsd-pi
    discord
    unstable.pear-desktop
    pavucontrol
    # Windows VM。コンテナランタイムは rootless podman を使う (インストール時に選択)。
    # podman-compose はパッケージのラッパーが PATH に足すので別途入れなくてよい。
    unstable.winboat

    unstable.gh
    nodejs
    python3
    unstable.uv
    unstable.volta
    nmap
    drawio
    gimp3
    unstable.ouch
    vlc

    (unstable.lutris.override {
      extraPkgs = p: with p; [
        wineWow64Packages.staging
        winetricks
        gamescope
        mangohud
        gamemode
        vulkan-tools
      ];
    })
    unstable.gamescope

    unstable.prismlauncher

    nautilus
    gedit
  ];

  programs.ags = {
    enable = true;
    configDir = ../../ags;
    extraPackages = with inputs.astal.packages.${pkgs.stdenv.hostPlatform.system}; [
      apps
      hyprland
      wireplumber
      mpris
      notifd
      tray
      bluetooth
      # ラップトップ用。電池もバックライトも無いホストでは AGS 側が実行時に
      # 検出してウィジェットを出さないので、ライブラリはどのホストにも入れておく
      # (ホストごとに ags/ のソースを変えずに済ませるため)。
      battery
      brightness
    ];
  };

  # 画像ビューワ (Wayland ネイティブ、装飾なし)
  programs.swayimg = {
    enable = true;
    # swayimg 5.x で INI 設定は廃止され Lua (init.lua) に移行した。
    # 未設定の項目・キーバインドは組み込みの既定値 (share/swayimg/example.lua) のまま
    initLua = ''
      swayimg.mode = "viewer"
      swayimg.decoration = false
      swayimg.appid = "swayimg"
      swayimg.antialiasing = true

      -- 1 枚開いても同ディレクトリの画像を送れるようにする
      swayimg.imagelist.adjacent = true
      swayimg.imagelist.order = "numeric"

      -- オーバーレイ表示は既定で消す (t でトグル。旧設定に合わせて i でも)
      swayimg.text.visible = false

      swayimg.viewer.default_scale = "optimal"
      swayimg.viewer.set_window_background(0x00000000) -- 背景は透過

      -- 旧 size=image 相当: 最初に開いた画像の実サイズにウィンドウを合わせる
      local sized = false
      swayimg.viewer.on_image_change(function()
        if sized then return end
        local img = swayimg.viewer.get_image()
        if img then
          sized = true
          swayimg.set_window_size(img.width, img.height)
        end
      end)

      swayimg.gallery.thumb_size = 200
      swayimg.gallery.pstore = true -- サムネイルを永続キャッシュ

      -- gallery は Return、slideshow は s (既定どおり)
      swayimg.viewer.on_key("Shift+g", function()
        swayimg.mode = "gallery"
      end)
      swayimg.viewer.on_key("i", function()
        swayimg.text.visible = not swayimg.text.visible
      end)
    '';
  };

  # moshi-hook の常駐。エージェントの hook が叩く Unix socket を張り、
  # 承認のやり取り用に Moshi へ WebSocket を維持する。
  # 上流の `moshi-hook service install` は ~/.config/systemd/user に命令的に
  # unit を書くので使わず、こちらで宣言的に持つ。
  # ペアリング済みの秘密は ~/.local/state/moshi/secrets.json (0600) にあり、
  # 実行時に書かれる可変状態なので home-manager の管理下には置かない。
  systemd.user.services.moshi-hook = {
    Unit = {
      Description = "Moshi hook daemon (agent hook socket + Moshi WebSocket bridge)";
      Documentation = "https://getmoshi.app/docs/hooks";
      After = [ "network.target" ];
    };
    Service = {
      ExecStart = "${moshi-hook}/bin/moshi-hook serve";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "default.target" ];
  };

  # Taildrop の受信を常駐化。Linux 版 Tailscale には GUI が無く、届いたファイルは
  # root 所有の受信箱 (/var/lib/tailscale/files) に溜まったままになるので、
  # `tailscale file get --loop` で届き次第 ~/Downloads に移す。
  # tailscaled の socket 経由で動くため modules/nixos/tailscale.nix の
  # --operator=yuta が前提 (root 不要)。`tailscale down` 中も tailscaled 自体は
  # 生きているので socket は切れず、そのまま待ち続ける。
  # 同名衝突は番号付きで別名保存 (送り直しで上書きされないように)。
  systemd.user.services.taildrop-receive = {
    Unit = {
      Description = "Taildrop の受信ファイルを ~/Downloads へ移す";
      Documentation = "https://tailscale.com/kb/1106/taildrop";
      After = [ "network.target" ];
    };
    Service = {
      ExecStart = lib.concatStringsSep " " [
        "${osConfig.services.tailscale.package}/bin/tailscale"
        "file" "get" "--loop" "--verbose" "--conflict=rename"
        "%h/Downloads"
      ];
      Restart = "always";
      RestartSec = 10;
    };
    Install.WantedBy = [ "default.target" ];
  };

  # PDF/DjVu/PS/コミックビューワ (キーボード駆動、装飾なし)
  # 同梱プラグイン: pdf-mupdf, djvu, ps, cb
  programs.zathura = {
    enable = true;
    options = {
      # GUI 要素は全部隠す ("c"=コマンドライン "s"=ステータスバー "h"/"v"=スクロールバー)。
      # `:` を押せばコマンドラインは一時的に出る
      guioptions = "";
      window-title-basename = true;
      statusbar-basename = true;
      render-loading = false;

      # 既定で反転表示にする (Ctrl+r でトグル)。色は Alacritty と同じ Monokai
      recolor = true;
      recolor-keephue = true; # 図表の色相は保つ
      recolor-lightcolor = "#272822";
      recolor-darkcolor = "#F8F8F2";
      default-bg = "#272822";
      default-fg = "#F8F8F2";
      statusbar-bg = "#272822";
      statusbar-fg = "#F8F8F2";
      inputbar-bg = "#272822";
      inputbar-fg = "#F8F8F2";
      highlight-color = "#F4BF75";
      highlight-active-color = "#F92672";
      font = "JetBrainsMono Nerd Font 11";

      adjust-open = "width"; # 論文は横幅合わせのほうが読みやすい
      scroll-page-aware = true;
      selection-clipboard = "clipboard";
      zoom-step = 10;
    };
    # キーバインドは既定の vim 風のまま (f=リンク follow, d=見開き, Ctrl+r=反転トグル,
    # Ctrl+n=ステータスバー一時表示, Tab=目次)
  };

  gtk = {
    enable = true;
    iconTheme = {
      package = pkgs.adwaita-icon-theme;
      name = "Adwaita";
    };
  };

  home.pointerCursor = {
    enable = true;
    package = pkgs.bibata-cursors;
    name = "Bibata-Modern-Classic";
    size = 24;
    gtk.enable = true;
    x11.enable = true;
    hyprcursor.enable = true;
  };

  # ランチャーはAGSに統合済み（ags/widget/Launcher.tsx）

  programs.git = {
    enable = true;
    settings = {
      user.Name = "yuta";
      user.email = "yusabo90002@gmail.com";
      core.editor = "nvim";
      credential.helper = "!${pkgs.unstable.gh}/bin/gh auth git-credential";
    };
  };

  # AGSバー（UWSMセッションに連動）
  # ags/ 以下のファイル変更時にユニットファイル内容が変わるよう、
  # X-Restart-Triggers にディレクトリの store path を埋め込む。
  # これで sd-switch が変更を検知して home-manager switch 時に自動再起動する。
  systemd.user.services.ags = {
    Unit = {
      Description = "AGS (Aylur's GTK Shell)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      X-Restart-Triggers = [ "${../../ags}" ];
    };
    Service = {
      Environment = [ "PRIMARY_MONITOR=${primaryMonitor}" ];
      ExecStart = "${config.programs.ags.finalPackage}/bin/ags run";
      Restart = "on-failure";
      RestartSec = 3;
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # polkit認証エージェント（GUIアプリの権限昇格パスワードダイアログ用）。
  # UWSMが起動するgraphical-session.targetに連動して自動起動する
  # systemd user service を生成する（ags/hypridle と同パターン）。
  # unstable hyprland と歩調を合わせて package も unstable を使う。
  services.hyprpolkitagent = {
    enable = true;
    package = pkgs.unstable.hyprpolkitagent;
  };

  # Claude Code sandbox: seccompバイナリをnpmグローバル探索パスに配置
  # Claude Codeがsettings.jsonのパスを読まないバグの回避策
  home.file.".npm/lib/node_modules/@anthropic-ai/sandbox-runtime/vendor/seccomp/x64/apply-seccomp".source =
    "${claude-code-seccomp}/bin/apply-seccomp";
  home.file.".npm/lib/node_modules/@anthropic-ai/sandbox-runtime/vendor/seccomp/x64/unix-block.bpf".source =
    "${claude-code-seccomp}/share/claude-code-seccomp/unix-block.bpf";

  programs.home-manager.enable = true;
  systemd.user.startServices = "sd-switch";
}
