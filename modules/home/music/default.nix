{ pkgs, ... }:
let
  # mopidy-youtube 3.7 は pykka の非公開属性 ThreadingFuture._queue を覗いているが、
  # pykka 4 で内部が Condition + _result に変わり、検索が
  # "'ThreadingFuture' object has no attribute '_queue'" で全滅する。
  # 同じ意味 (値がセット済みか) の判定に置き換える。
  mopidy-youtube = pkgs.mopidy-youtube.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace mopidy_youtube/youtube.py \
        --replace-fail 'not future._queue.empty()' 'future._result is not None'

      # YouTube Music API 経由のプレイリスト取得が 50 曲で打ち切られる。
      # 呼び出し側は 50 件ずつページングする前提だが、この API 実装は次ページを
      # 返さない (nextPageToken 常に None) うえ、ytmusicapi の get_playlist も
      # 既定で 100 件まで。一度に全件取って、上限は playlist_max_videos に任せる。
      substituteInPlace mopidy_youtube/apis/youtube_music.py \
        --replace-fail 'result = ytmusic.get_playlist(id)' 'result = ytmusic.get_playlist(id, limit=None)' \
        --replace-fail 'items = items[:max_results]' 'pass'

      # キャッシュ済みのジャケットを "/youtube/<id>.webp" という Mopidy の HTTP
      # サーバー基準の相対パスで返すので、MPRIS の artUrl も相対パスになり
      # AGS (AstalMpris) が "failed to copy ... Operation not supported" で読めない。
      # キャッシュファイルを直接指す file:// URI にする。
      substituteInPlace mopidy_youtube/backend.py \
        --replace-fail 'Image(uri=f"/youtube/{video_id}.webp")' \
                       'Image(uri="file://" + os.path.join(youtube.cache_location, f"{video_id}.webp"))' \
        --replace-fail 'Image(uri=f"/youtube/{video_id}.jpg")' \
                       'Image(uri="file://" + os.path.join(youtube.cache_location, f"{video_id}.jpg"))'
    '';
  });

  # rmpc は MPD 0.23.5+ 前提だが mopidy-mpd は 0.19 相当。そのままだと接続時の
  # binarylimit で落ち、検索もフィルタ式で弾かれるので互換層を足す (中身は .py 側)。
  # music_db.py の末尾に追記して、検索クエリ変換関数をモジュール内で差し替える。
  mopidy-mpd = pkgs.mopidy-mpd.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      cat ${./mopidy-mpd-compat.py} >> $(find . -path '*/mopidy_mpd/protocol/music_db.py')
    '';
  });

  # mopidy-mpris は CanGoNext / CanGoPrevious の変化をリピート等のオプション変更時にしか
  # 通知しない (tracklist_changed は TODO のまま空)。AstalMpris は通知された値を
  # 持ち続けるので、キューが空の状態で接続すると AGS の曲送りボタンが無効のまま残る。
  # 再生開始・状態変化・キュー変更のたびに一緒に通知させる。
  mopidy-mpris = pkgs.mopidy-mpris.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      f=$(find . -path '*/mopidy_mpris/frontend.py')
      substituteInPlace "$f" \
        --replace-fail '["PlaybackStatus", "Metadata"]' \
                       '["PlaybackStatus", "Metadata", "CanGoNext", "CanGoPrevious"]' \
        --replace-fail 'pass  # TODO Implement if adding tracklist support' \
                       '_emit_properties_changed(self.mpris.player, ["CanGoNext", "CanGoPrevious"])'
    '';
  });
in
{
  # YouTube Music を MPD プロトコルで扱う。
  # Mopidy が mpd 互換サーバーとして 6600 番を開き、rmpc などの mpd クライアントから
  # 検索・再生する。ストリームの解決は mopidy-youtube → yt-dlp。
  # YouTube 側の仕様変更で再生できなくなったら、まず yt-dlp の更新を疑う。
  services.mopidy = {
    enable = true;
    extensionPackages = [
      mopidy-mpd
      mopidy-youtube
      # AGS バー (astal mpris) / playerctl / メディアキーから操作できるようにする
      mopidy-mpris
    ];
    settings = {
      # YouTube の Opus はデコードすると 0 dBFS を超える (+1〜2 dB) 曲が多い。
      # 既定の autoaudiosink だと pulsesink が S16LE で繋がり、超えた分が整数化で
      # 1 曲あたり数百〜千サンプル単位でクリップしてプチ・ジリ音になる。
      # float のまま PipeWire に渡し、シンク音量 (float 演算) で下げてから整数化させる。
      audio.output = "audioconvert ! audio/x-raw,format=F32LE ! autoaudiosink";
      # 終了時のキュー・再生位置・リピート等を保存し、次の起動時に戻す
      # (~/.local/share/mopidy/core/state.json.gz)。自動再生はしない
      core.restore_state = true;
      mpd = {
        # tailnet などから触らせない。外から操作したくなったらここを広げる
        hostname = "127.0.0.1";
        port = 6600;
      };
      # rmpc の Playlists タブ (6) に出るプレイリスト。
      # ~/.local/share/mopidy/m3u/<名前>.m3u8 に `youtube:playlist:<ID>` を 1 行書くと、
      # 読み込み時に YouTube のプレイリスト全体に展開される。限定公開でも ID さえ
      # 分かればログイン無しで読める。ID はリンクを知っていれば見られる類の情報
      # なので、Nix (誰でも読める store / git) には置かず手で管理する。
      # (m3u 自体は Mopidy 同梱の拡張で、既定で有効・置き場所もこの既定値)
      youtube = {
        # 上流既定は youtube_dl (同梱されていない)
        youtube_dl_package = "yt_dlp";
        # yt-dlp が返す googlevideo の URL を GStreamer に直接渡すと 403 になる
        # (HLS も https 直リンクも。yt-dlp 自身のダウンロードは通る)。
        # キャッシュを有効にすると yt-dlp で ~/.cache/mopidy/youtube に落としてから
        # そのファイルを再生するので、こちらしか実用にならない。
        allow_cache = true;
        # YouTube Music API (ytmusicapi) で検索する。通常の YouTube 検索より曲単位で揃う
        musicapi_enabled = true;
        search_results = 30;
        # 自分のプレイリスト (下の m3u から読む) を丸ごと入れたいので大きめに
        playlist_max_videos = 1000;
        # キューが尽きたら関連曲を流し続ける (YouTube Music のラジオ相当)
        autoplay_enabled = true;
      };
    };
  };

  # mopidy-youtube はキューが変わるたびにキュー全曲を yt-dlp で順にキャッシュしに行き、
  # その間は SIGTERM で止まらない (switch 時に既定の 90 秒待ってから SIGKILL になる)。
  # 待っても得が無いので早めに殺す。殺すと書きかけの音声ファイルが残るが、
  # メタデータ (<id>.json) はダウンロード完了後に書かれるので、起動時に .json の
  # 無い音声ファイルを消せば途中で切れた曲を再生してしまうことはない。
  systemd.user.services.mopidy.Service = {
    TimeoutStopSec = 10;
    ExecStartPre = toString (pkgs.writeShellScript "mopidy-youtube-cache-cleanup" ''
      dir="''${XDG_CACHE_HOME:-$HOME/.cache}/mopidy/youtube"
      [ -d "$dir" ] || exit 0
      for f in "$dir"/*.webm "$dir"/*.m4a "$dir"/*.mp3 "$dir"/*.ogg; do
        [ -e "$f" ] || continue
        [ -e "''${f%.*}.json" ] || rm -f -- "$f"
      done
    '');
  };

  # 上のキャッシュは放っておくと際限なく溜まるので、30 日触っていないものを消す
  # (user の systemd-tmpfiles-clean.timer が日次で回す)
  systemd.user.tmpfiles.rules = [
    "e %h/.cache/mopidy/youtube - - - 30d"
  ];

  programs.rmpc = {
    enable = true;
    # 未指定の項目は rmpc の既定値。mopidy-mpd は MPD 0.19 相当で、rmpc は
    # 0.23.5 未満だと起動時に警告を出すが、互換層で再生・キュー・検索・
    # アルバムアート (YouTube のサムネイル) は動く。
    config = ''
      #![enable(implicit_some)]
      #![enable(unwrap_newtypes)]
      #![enable(unwrap_variant_newtypes)]
      (
          address: "127.0.0.1:6600",
          volume_step: 5,
          enable_mouse: true,
          // rio は自動判別の対象外なので明示する。rio は Kitty / Sixel / iTerm2 に対応するが、
          // Sixel だとウインドウ移動・リサイズ時に古い画像が残ってずれるので Kitty にする
          // (Kitty は端末側が画像の配置・削除を管理するので追従するはず)。
          // alacritty で開くと画像は崩れるので、rmpc は rio で使う
          album_art: (
              method: Kitty,
              max_size_px: (width: 600, height: 600),
          ),
      )
    '';
  };
}
