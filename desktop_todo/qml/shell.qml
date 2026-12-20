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
        file.setText(JSON.stringify(Object.assign(card.snapshot(), {x: card.x, y: card.y}), null, 2) + "\n")
    }

    TodoCard {
        id: card
        ready: false
        theme: themeSource.palette
        onFocusFinished: notify.running = true
        width: Math.min(implicitWidth, panel.width)
        x: Math.max(0, Math.min(panel.position.x, panel.width - width))
        y: Math.max(0, Math.min(panel.position.y, panel.height - height))
        onMoveTo: (left, top) => panel.position = Qt.point(left, top)
        onMoved: {
            panel.position = Qt.point(Math.round(x), Math.round(y))
            panel.save()
        }
        onRetry: panel.save()
        onEdited: panel.save()
    }

    // Send the request over stdin. Neither tasks nor credentials belong in argv.
    Connections {
        target: card.sync
        function onRequest(payload) {
            worker.payload = payload
            worker.running = true
            watchdog.restart()
        }
    }
    Process {
        id: worker
        property string payload: ""
        command: ["python3", "-I", Quickshell.shellPath("todoist_sync.py")]
        stdinEnabled: true
        stdout: StdioCollector { id: result; waitForEnd: true }
        onStarted: {
            write(payload + "\n")
            payload = ""
        }
        onExited: (code, status) => {
            watchdog.stop()
            payload = ""
            card.sync.receive(code === 0 && status === 0 ? result.text : "")
        }
    }
    Timer {
        id: watchdog
        interval: 75000
        onTriggered: {
            worker.payload = ""
            worker.running = false
            card.sync.receive("")
        }
    }

    Noctalia { id: themeSource }

    Process {
        id: notify
        command: ["notify-send", "-a", "Desktop Todo", "Focus session complete"]
    }

    IpcHandler {
        target: "todo"
        function capture(): void {
            if (overlay.visible) popup.dismiss()
            else {
                overlay.visible = true
                Qt.callLater(() => popup.activate())
            }
        }
        function status(): string {
            return JSON.stringify({ready: card.ready, capture: overlay.visible, syncing: card.sync.connected,
                                   themed: !!card.theme && card.followTheme, saved: !card.saveFailed})
        }
    }

    PanelWindow {
        id: overlay
        visible: false
        screen: panel.screen
        WlrLayershell.namespace: "desktop-todo-capture"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        implicitWidth: Math.min(426, screen.width)
        implicitHeight: popup.implicitHeight

        QuickCapture {
            id: popup
            width: parent.width
            host: card
            onDismissed: overlay.visible = false
        }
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
