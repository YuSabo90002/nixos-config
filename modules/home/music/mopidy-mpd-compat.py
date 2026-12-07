

# --- modules/home/music から追記: 新しめの MPD クライアント (rmpc) 向けの互換層 ---
# mopidy-mpd 3.x は MPD 0.19 相当のプロトコルしか話さない。

import re as _re


# binarylimit (MPD 0.22.4+): rmpc が接続直後に送り、unknown command だと接続ごと
# 失敗する。バイナリ応答 (albumart 等) の分割サイズ指定で、mopidy-mpd は
# バイナリ系コマンドを持たないので何もしなくてよい。
@protocol.commands.add("binarylimit")
def binarylimit(context, size):
    context.session.binary_limit = max(64, int(size))


# フィルタ式 (MPD 0.21+): rmpc の検索は `search "((any contains 'foo'))"` の形で送る。
# 旧形式 (`search any foo`) しか解釈しないので、肯定条件の AND だけ旧形式の
# クエリに読み替える。否定 (!=, !~) や OR はそもそも Mopidy の検索 API に無いので
# 黙って捨てる。式の後ろに付く sort / window 等の引数も無視する。
_FILTER_RE = _re.compile(
    r"""\(\s*([A-Za-z_]+)\s+(==|contains|starts_with|=~)\s+"""
    r"""(?:'((?:\\.|[^'\\])*)'|"((?:\\.|[^"\\])*)")\s*\)"""
)

_query_from_old_style_parameters = _query_from_mpd_search_parameters


def _query_from_mpd_search_parameters(parameters, mapping):
    parameters = list(parameters)
    if not (parameters and parameters[0].lstrip().startswith("(")):
        return _query_from_old_style_parameters(parameters, mapping)
    query = {}
    for tag, _op, single, double in _FILTER_RE.findall(parameters[0]):
        field = mapping.get(tag.lower())
        if not field:
            raise exceptions.MpdArgError("incorrect arguments")
        value = _re.sub(r"\\(.)", r"\1", single or double)
        if value.strip():
            query.setdefault(field, []).append(value)
    return query


# --- アルバムアート (albumart / readpicture) ---
# mopidy-mpd はどちらも持たず、送信路も文字列の行しか扱えない (制御文字を剥がして
# UTF-8 で encode する)。応答の行リストに _Binary を混ぜて、MpdSession.send_lines
# の差し替えでそこだけ生バイトとして送る。
# 画像は Mopidy の library.get_images (mopidy-youtube ならサムネイル) から取る。

import collections as _collections
import logging as _logging
import os as _os
import urllib.request as _urlrequest

_logger = _logging.getLogger("mopidy_mpd.compat")
_DEFAULT_BINARY_LIMIT = 8192
_IMAGE_CACHE = _collections.OrderedDict()  # uri -> bytes | None (画像無し)
_IMAGE_CACHE_SIZE = 32


# 応答の行は dispatcher 内で str として扱われる (末尾行の startswith("ACK") 判定や
# デバッグログの join) ので、中身が空の str に見せかけてバイト列を持たせる。
class _Binary(str):
    def __new__(cls, data):
        obj = super().__new__(cls, "")
        obj.data = data
        return obj


# このファイルは protocol パッケージの読み込み中に実行され、その時点の
# mopidy_mpd.session は読み込み途中 (循環 import) なので、差し替えは
# 初回のバイナリ系コマンド実行時に行う。応答の送信はハンドラが返った後なので間に合う。
def _patch_session():
    from mopidy_mpd import network as _network
    from mopidy_mpd import session as _session

    cls = _session.MpdSession
    if getattr(cls, "_compat_binary", False):
        return
    cls._compat_binary = True
    original_send_lines = cls.send_lines

    def send_lines(self, lines):
        if not any(isinstance(line, _Binary) for line in lines):
            return original_send_lines(self, lines)
        data = b""
        for line in lines:
            if isinstance(line, _Binary):
                line = line.data
            else:
                line = self.encode(line.translate(_network.CONTROL_CHARS))
            data += line + self.terminator
        self.connection.queue_send(data)

    cls.send_lines = send_lines



def _fetch_image(core, uri):
    if uri in _IMAGE_CACHE:
        _IMAGE_CACHE.move_to_end(uri)
        return _IMAGE_CACHE[uri]

    data = None
    images = core.library.get_images([uri]).get().get(uri) or []
    # 幅の大きい順に試す (幅不明は後回し)
    for image in sorted(images, key=lambda i: i.width or 0, reverse=True):
        try:
            if image.uri.startswith("/"):
                # mopidy-youtube のキャッシュの相対パス (/youtube/<id>.webp)。
                # default.nix のパッチで file:// になったので通常は来ないが念のため
                from mopidy_youtube import youtube as _yt

                if not _yt.cache_location:
                    continue
                path = _os.path.join(_yt.cache_location, _os.path.basename(image.uri))
                with open(path, "rb") as f:
                    data = f.read()
            else:
                # file:// (キャッシュ) と http(s):// (サムネイル) の両方を urlopen で読む
                with _urlrequest.urlopen(image.uri, timeout=10) as res:
                    data = res.read()
            break
        except Exception as exc:
            _logger.debug("albumart: %s の取得に失敗: %s", image.uri, exc)

    _IMAGE_CACHE[uri] = data
    while len(_IMAGE_CACHE) > _IMAGE_CACHE_SIZE:
        _IMAGE_CACHE.popitem(last=False)
    return data


def _binary_response(context, uri, offset, extra=()):
    _patch_session()
    data = _fetch_image(context.core, uri)
    if not data:
        return None
    offset = int(offset)
    limit = getattr(context.session, "binary_limit", _DEFAULT_BINARY_LIMIT)
    chunk = data[offset : offset + limit]
    return [("size", len(data)), *extra, ("binary", len(chunk)), _Binary(chunk)]


@protocol.commands.add("albumart")
def albumart(context, uri, offset):
    response = _binary_response(context, uri, offset)
    if response is None:
        raise exceptions.MpdNoExistError("No file exists")
    return response


# MPD では埋め込み画像用だが、Mopidy に埋め込み/フォルダの区別は無いので同じものを返す。
# 画像が無いときは MPD 同様、空の OK を返す。
@protocol.commands.add("readpicture")
def readpicture(context, uri, offset):
    return _binary_response(context, uri, offset)
