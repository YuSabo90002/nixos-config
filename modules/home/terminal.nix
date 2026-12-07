{ pkgs, ... }:
let
  # Monokai。alacritty と rio で共有する
  monokai = {
    background = "#272822";
    foreground = "#F8F8F2";
    normal = {
      black   = "#272822";
      red     = "#F92672";
      green   = "#A6E22E";
      yellow  = "#F4BF75";
      blue    = "#66D9EF";
      magenta = "#AE81FF";
      cyan    = "#A1EFE4";
      white   = "#F8F8F2";
    };
    bright = {
      black   = "#75715E";
      red     = "#F92672";
      green   = "#A6E22E";
      yellow  = "#F4BF75";
      blue    = "#66D9EF";
      magenta = "#AE81FF";
      cyan    = "#A1EFE4";
      white   = "#F9F8F5";
    };
  };
in
{
  programs.alacritty = {
    enable = true;
    settings = {
      terminal.shell = {
        program = "${pkgs.nushell}/bin/nu";
      };
      window = {
        padding = { x = 8; y = 8; };
        dynamic_padding = true;
        opacity = 0.85;
      };
      font = {
        normal = { family = "JetBrainsMono Nerd Font"; style = "Regular"; };
        bold = { family = "JetBrainsMono Nerd Font"; style = "Bold"; };
        size = 13.0;
      };
      cursor = {
        style = { shape = "Block"; blinking = "On"; };
        blink_interval = 500;
      };
      scrolling = {
        history = 10000;
      };
      colors = {
        primary = { inherit (monokai) background foreground; };
        inherit (monokai) normal bright;
      };
    };
  };

  # 既定ターミナル (Hyprland の mod+Return)。alacritty は当面併存させる。
  # alacritty と違い Sixel / iTerm2 の画像表示に対応 (rmpc のアルバムアート用)。
  # 1.0 前で開発が速いので unstable を使う。
  programs.rio = {
    enable = true;
    package = pkgs.unstable.rio;
    settings = {
      shell = {
        program = "${pkgs.nushell}/bin/nu";
        args = [ ];
      };
      # タブは tmux / Hyprland でまかなうので、タブバーを出さない
      navigation.mode = "Plain";
      # タイトルバーは Hyprland 下では不要
      window = {
        decorations = "Disabled";
        opacity = 0.85;
      };
      margin = [ 8 ];
      # Rio は fontconfig のフォールバック順を使わず独自に CJK を探すため、
      # 漢字が中国語字形になったり、和欧でベースラインがずれたりする。
      # 欧文 JetBrains Mono + 和文 BIZ UDゴシック を 1 本に合成した UDEV Gothic を使い、
      # フォールバック自体を起こさない (NFLG = 半角:全角 1:2 + リガチャ有り)。
      fonts = {
        family = "UDEV Gothic NFLG";
        size = 17; # 単位が alacritty (pt) と違う。見た目で要調整
      };
      cursor = {
        shape = "block";
        blinking = true;
        blinking-interval = 500;
      };
      confirm-before-quit = false;
      colors = {
        inherit (monokai) background foreground;
        cursor = monokai.foreground;
      }
      // monokai.normal
      // pkgs.lib.mapAttrs' (n: v: pkgs.lib.nameValuePair "light-${n}" v) monokai.bright;
    };
  };
}
