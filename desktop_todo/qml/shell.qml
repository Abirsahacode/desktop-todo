import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: panel

    readonly property string outputName: Quickshell.env("DESKTOP_TODO_OUTPUT") || ""
    screen: Quickshell.screens.find(s => s.name === outputName) ?? Quickshell.screens[0]
    WlrLayershell.namespace: "desktop-todo"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    // Keep the Wayland surface still. Only the card receives pointer events.
    anchors { top: true; bottom: true; left: true; right: true }
    mask: Region { item: card }

    property point position: Qt.point(width - card.width - 24, 64)

    function save() {
        if (!card.ready) return
        file.setText(JSON.stringify({
            version: 1, x: card.x, y: card.y, tasks: card.tasks.snapshot()
        }, null, 2) + "\n")
    }

    TodoCard {
        id: card
        ready: false
        width: Math.min(implicitWidth, panel.width)
        x: Math.max(0, Math.min(panel.position.x, panel.width - width))
        y: Math.max(0, Math.min(panel.position.y, panel.height - height))
        onMoveTo: (left, top) => panel.position = Qt.point(left, top)
        onMoved: {
            panel.position = Qt.point(Math.round(x), Math.round(y))
            panel.save()
        }
        onRetry: panel.save()
        tasks.onEdited: panel.save()
    }

    // Running straight from a checkout works even before the first save.
    readonly property string folder: (Quickshell.env("XDG_DATA_HOME")
                                      || Quickshell.env("HOME") + "/.local/share") + "/desktop-todo"
    Process {
        command: ["mkdir", "-p", "-m", "700", "--", panel.folder]
        running: true
        onExited: (code, status) => {
            if (code === 0 && status === 0)
                file.path = panel.folder + "/tasks.json"
            else
                card.loadError = "Couldn’t create the data folder."
        }
    }

    FileView {
        id: file
        printErrors: false
        blockWrites: true
        atomicWrites: true
        onLoaded: {
            if (card.ready) return
            const state = card.restore(text())
            if (state && Number.isFinite(state.x) && Number.isFinite(state.y))
                panel.position = Qt.point(state.x, state.y)
        }
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                card.ready = true
            else
                card.loadError = "Couldn’t read tasks.json. Check file permissions."
        }
        onSaveFailed: card.saveFailed = true
        onSaved: card.saveFailed = false
    }
}
