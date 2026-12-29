{ config, pkgs, flake, ... }: {
  time.timeZone = "Asia/Tokyo";

  i18n.defaultLocale = "ja_JP.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "ja_JP.UTF-8";
    LC_IDENTIFICATION = "ja_JP.UTF-8";
    LC_MEASUREMENT = "ja_JP.UTF-8";
    LC_MONETARY = "ja_JP.UTF-8";
    LC_NAME = "ja_JP.UTF-8";
    LC_NUMERIC = "ja_JP.UTF-8";
    LC_PAPER = "ja_JP.UTF-8";
    LC_TELEPHONE = "ja_JP.UTF-8";
    LC_TIME = "ja_JP.UTF-8";
  };
  i18n.supportedLocales = [
    "ja_JP.UTF-8/UTF-8"
    "en_US.UTF-8/UTF-8"
  ];

  console = {
    font = "Lat2-Terminus16";
    useXkbConfig = true;
  };

  fonts = {
    packages = with pkgs; [
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-cjk-serif
      noto-fonts-color-emoji
      nerd-fonts.jetbrains-mono
      hackgen-nf-font
      udev-gothic-nf # JetBrains Mono + BIZ UDゴシック の合成。Rio 用
      font-awesome
      ipaexfont
      # Outfit は単体パッケージが無いので google-fonts から抜き出す (可変フォント 1 本)
      (google-fonts.override { fonts = [ "Outfit" ]; })
    ];
    fontconfig = {
      defaultFonts = {
        serif = [ "Noto Serif CJK JP" ];
        sansSerif = [ "Noto Sans CJK JP" ];
        monospace = [ "JetBrainsMono Nerd Font" "HackGen Console NF" ];
      };
    };
  };

  i18n.inputMethod = {
    enable = true;
    type = "fcitx5";
    fcitx5.waylandFrontend = true;
    fcitx5.addons = with pkgs; [
      fcitx5-skk
      fcitx5-gtk

      # 自作の入力メソッド (上流 flake)。master 辞書も同梱。DictionaryPath は設定せず
      # 空のままにしておく: 空なら StandardPaths で sekka/master-dict.db を探索し、
      # fcitx5-with-addons のラッパーが symlinkJoin の share を XDG_DATA_DIRS に足すので
      # 見つかる。明示パスを書くと探索へのフォールバックが無効になる。
      flake.inputs.sekka.packages.${pkgs.stdenv.hostPlatform.system}.default

      # 暗黙確定型の自作 IM (上流 flake)。mitsume-v1-nano を同梱
      flake.inputs.fluentim.packages.${pkgs.stdenv.hostPlatform.system}.fluentim

      # Meltype (半角/全角 不要の日英自動判別)。上流 flake、overlays/default.nix 参照
      fcitx5-meltype
    ];
  };

  # fcitx5-with-addons はラッパーが FCITX_ADDON_DIRS / XDG_DATA_DIRS を自身の store パスに
  # 固定するので、switch してもログイン時に起動した古いラッパーのアドオン (sekka 等) のまま
  # 動き続ける。トレイの「再起動」も同じ環境変数を引き継いで再 exec するだけなので効かない。
  # switch 時に走るユーザー側アクティベーションで、動作中のラッパーが現世代と違えば
  # autostart ユニットを再起動して新しいラッパーから起動し直す。
  system.userActivationScripts.fcitx5-restart-on-update.text = ''
    unit=app-org.fcitx.Fcitx5@autostart.service
    want=${config.i18n.inputMethod.package}/bin/fcitx5
    pid=$(${pkgs.systemd}/bin/systemctl --user show -p MainPID --value "$unit" 2>/dev/null || true)
    if [ -n "$pid" ] && [ "$pid" != 0 ] && [ -r "/proc/$pid/cmdline" ]; then
      cur=$(${pkgs.coreutils}/bin/tr '\0' '\n' < "/proc/$pid/cmdline" | ${pkgs.coreutils}/bin/head -n1)
      if [ "$cur" != "$want" ]; then
        echo "fcitx5 を新しい世代で再起動します ($cur -> $want)"
        ${pkgs.systemd}/bin/systemctl --user daemon-reload || true
        ${pkgs.systemd}/bin/systemctl --user restart "$unit" || true
      fi
    fi
  '';

  # NTPサーバを日本国内サーバ（NICT）に設定
  services.timesyncd = {
    enable = true;
    servers = [
      "ntp.nict.jp"
      "ntp.jst.mfeed.ad.jp"
    ];
    fallbackServers = [
      "0.nixos.pool.ntp.org"
      "1.nixos.pool.ntp.org"
      "2.nixos.pool.ntp.org"
      "3.nixos.pool.ntp.org"
    ];
  };

  services.xserver.desktopManager.runXdgAutostartIfNone = true;
}
