import QtQuick

Window {
    id: win
    required property var storage
    title: "Desktop Todo"
    color: "#151b1e"
    width: card.implicitWidth
    height: Math.ceil(card.implicitHeight)
    minimumWidth: card.implicitWidth
    maximumWidth: minimumWidth
    minimumHeight: Math.ceil(card.implicitHeight)
    maximumHeight: minimumHeight
    flags: Qt.Window | Qt.WindowTitleHint | Qt.WindowSystemMenuHint
           | Qt.WindowMinimizeButtonHint | Qt.WindowCloseButtonHint
           | (card.pinned ? Qt.WindowStaysOnTopHint : 0)

    function save() {
        if (!card.ready) return
        card.saveFailed = !storage.save(JSON.stringify({
            version: 1, pinned: card.pinned, tasks: card.tasks.snapshot()
        }, null, 2) + "\n")
    }

    Component.onCompleted: {
        const data = storage.read()
        if (data === null) {
            card.loadError = "Couldn’t read window.json. Check file permissions."
        } else {
            const state = card.restore(data)
            if (state) card.pinned = state.pinned === true
        }
        show()
    }

    TodoCard {
        id: card
        ready: false
        desktopLayer: false
        anchors.centerIn: parent
        color: win.color
        radius: 0
        tasks.onEdited: win.save()
        onRetry: win.save()
        onPinnedChanged: if (win.visible) win.save()
    }
}
