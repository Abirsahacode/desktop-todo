import QtQml
import Quickshell
import Quickshell.Io

QtObject {
    id: theme
    readonly property string base: Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"
    readonly property var palette: kitty.colors ?? legacy.colors

    function validated(colors) {
        return Object.values(colors).every(value => /^#[a-f\d]{6}$/i.test(value)) ? colors : null
    }

    // Read the live Noctalia template if available, then fall back to older shells.
    readonly property FileView kitty: FileView {
        property var colors: null
        path: theme.base + "/kitty/themes/noctalia.conf"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: colors = null
        onLoaded: {
            const keys = {}
            for (const line of text().split("\n")) {
                const match = line.match(/^\s*(\w+)\s+(#[a-f\d]{6})\s*$/i)
                if (match) keys[match[1]] = match[2]
            }
            colors = theme.validated({
                surface: keys.background, ink: keys.foreground, muted: keys.inactive_tab_foreground,
                accent: keys.active_tab_background, onAccent: keys.active_tab_foreground
            })
        }
    }
    readonly property FileView legacy: FileView {
        property var colors: null
        path: theme.base + "/noctalia/colors.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: colors = null
        onLoaded: {
            try {
                const data = JSON.parse(text())
                colors = theme.validated({
                    surface: data.mSurface, ink: data.mOnSurface, muted: data.mOnSurfaceVariant,
                    accent: data.mPrimary, onAccent: data.mOnPrimary
                })
            } catch (e) { colors = null }
        }
    }
}
