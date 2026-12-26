import { createRoot } from "ags"
import { Gdk, Gtk } from "ags/gtk4"
import app from "ags/gtk4/app"
import style from "./style.scss"
import Bar from "./widget/Bar"
import StatusPanel from "./widget/StatusPanel"
import CalendarPopup from "./widget/CalendarPopup"
import NotificationPopups from "./widget/NotificationPopups"
import Launcher, { toggleLauncher } from "./widget/Launcher"
import { takeScreenshot } from "./widget/Screenshot"
import Hyprland from "gi://AstalHyprland"
import GLib from "gi://GLib"

const settings = Gtk.Settings.get_default()!
settings.gtkApplicationPreferDarkTheme = true

// Hyprlandのモニター名からGdkMonitorを探す
// 接続直後の Gdk.Monitor は connector がまだ null のことがあるので、
// 名前が空のときは何にもマッチさせない (null === null で誤マッチする)。
function findGdkMonitor(name: string | null): Gdk.Monitor | null {
  if (!name) return null
  const display = Gdk.Display.get_default()!
  const monitors = display.get_monitors()
  for (let i = 0; i < monitors.get_n_items(); i++) {
    const gdkMon = monitors.get_item(i) as Gdk.Monitor
    if (gdkMon.get_connector() === name) {
      return gdkMon
    }
  }
  return null
}

app.start({
  css: style,
  instanceName: "yuta-shell",
  main() {
    const hyprland = Hyprland.get_default()

    // 主モニターのコネクタ名。ホスト設定 (my.monitors の primary = true) から
    // systemd ユニットの PRIMARY_MONITOR 経由で渡る。素の `ags run` で起動した
    // ときは未設定になるので、Hyprland が返す先頭のモニターで代用する。
    const MAIN_MONITOR = GLib.getenv("PRIMARY_MONITOR") ?? hyprland.monitors[0]?.name ?? ""

    // モニター名でバー一式を管理（Hyprland IDはGDKインデックスと一致しない場合がある）
    //
    // monitor-added / items-changed のシグナルハンドラは gnim の追跡スコープ
    // (Scope.current) の外で走る。そこで素の JSX を作ると For などが
    // "cannot get scope: out of tracking context" で例外を投げてバーが出来ない。
    // DP モニターは DPMS off で切断扱いになり、復帰時にこの経路でバーを
    // 作り直すので、モニターごとに createRoot で独立したスコープを持たせ、
    // 削除時に dispose して購読も解放する。
    //
    // 破棄は close() ではなく destroy() で行う。GTK4 の gtk_window_close() は
    // 未 realize のウィンドウに対して何もしない。モニター切断中は
    // gtk4-layer-shell がサーフェスを unrealize していることがあり、close() が
    // 素通りしたバーが復帰時に出力未指定のまま再マップされ、別モニターに
    // 重なって「バーが増える」原因になっていた。
    //
    // また Hyprland の IPC と Wayland の wl_output は別経路なので、monitor-added
    // の時点で GDK 側にはまだ切断前の (直後に invalidate される) Gdk.Monitor が
    // 残っていることがある。それで作ったバーは invalidate 時に出力未指定へ
    // 落とされるため、invalidate を受けたら作り直す。
    type MonitorWidgets = { gdkMon: Gdk.Monitor; windows: Gtk.Window[]; dispose: () => void }
    const perMonitor = new Map<string, MonitorWidgets>()

    const removeBar = (name: string) => {
      const entry = perMonitor.get(name)
      if (!entry) return
      perMonitor.delete(name)
      for (const w of entry.windows) w.destroy()
      entry.dispose()
    }

    // 再接続の直後は AstalHyprland の monitors にも name が null のモニターが
    // 一瞬載る。これを通すと "null" をキーにしたバー一式が作られて二重になり、
    // openMonitor (null) と connector (null) が一致してカレンダーまで開いていた。
    // 名前が確定した時点の monitor-added / items-changed で作られるので無視する。
    const ensureBar = (monitor: { id: number; name: string | null }) => {
      if (!monitor.name) return
      const gdkMon = findGdkMonitor(monitor.name)
      const existing = perMonitor.get(monitor.name)
      if (existing) {
        // 同じ有効な Gdk.Monitor に載っていればそのまま
        if (existing.gdkMon === gdkMon && gdkMon.is_valid()) return
        removeBar(monitor.name)
      }
      if (!gdkMon || !gdkMon.is_valid()) return
      const isMain = monitor.name === MAIN_MONITOR
      try {
        const entry = createRoot((dispose) => {
          const windows = [Bar(gdkMon, isMain), CalendarPopup(gdkMon)] as Gtk.Window[]
          if (isMain) windows.push(StatusPanel(gdkMon) as Gtk.Window)
          return { gdkMon, windows, dispose }
        })
        perMonitor.set(monitor.name, entry)
        gdkMon.connect("invalidate", () => {
          if (perMonitor.get(monitor.name) !== entry) return
          removeBar(monitor.name)
          // 新しい Gdk.Monitor が既に来ていれば作り直す (まだなら items-changed で作られる)
          GLib.idle_add(GLib.PRIORITY_DEFAULT, () => {
            ensureAll()
            return GLib.SOURCE_REMOVE
          })
        })
      } catch (e) {
        console.error(`バーの作成に失敗 (${monitor.name}):`, e)
      }
    }

    const ensureAll = () => {
      for (const monitor of hyprland.monitors) ensureBar(monitor)
    }

    hyprland.connect("monitor-added", (_, monitor) => {
      ensureBar(monitor)
    })

    hyprland.connect("monitor-removed", () => {
      // monitor-removedはidで来るので、残っているHyprlandモニターに含まれない名前を消す
      for (const name of [...perMonitor.keys()]) {
        if (!hyprland.monitors.some((m: { name: string }) => m.name === name)) {
          removeBar(name)
        }
      }
    })

    // GDKモニターリストの変更を監視
    // sleep復帰時、Hyprlandのmonitor-addedよりGDKモニター追加が遅れることがあるため、
    // GDK側の変更でもバー作成を試みる
    const display = Gdk.Display.get_default()!
    const gdkMonitors = display.get_monitors()
    gdkMonitors.connect("items-changed", () => ensureAll())

    // リスナー接続後にモニター一覧をチェック
    // これにより、リスナー接続前に追加されたモニターも漏れなくバーが作成される
    ensureAll()

    NotificationPopups()

    // メインモニターにランチャーを表示
    const mainGdk = findGdkMonitor(MAIN_MONITOR)
    if (mainGdk) Launcher(mainGdk)
  },
  requestHandler(argv: string[], respond: (res: string) => void) {
    // `ags request -i yuta-shell screenshot region|output` (hypr/hyprland.lua から呼ぶ)
    const screenshotMode = argv[argv.indexOf("screenshot") + 1]
    if (argv.includes("toggle-launcher")) {
      toggleLauncher()
      respond("ok")
    } else if (argv.includes("screenshot") && (screenshotMode === "region" || screenshotMode === "output")) {
      takeScreenshot(screenshotMode, findGdkMonitor)
      respond("ok")
    } else {
      respond("unknown")
    }
  },
})
