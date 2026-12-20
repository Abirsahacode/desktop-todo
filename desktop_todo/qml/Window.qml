import QtQuick

Window {
    id: win
    required property var storage
    title: "Desktop Todo"
    width: card.implicitWidth
    height: Math.ceil(card.implicitHeight)
    minimumWidth: card.implicitWidth
    maximumWidth: minimumWidth
    minimumHeight: Math.ceil(card.implicitHeight)
    maximumHeight: minimumHeight
    color: "transparent"
    flags: Qt.Window | Qt.WindowTitleHint | Qt.WindowSystemMenuHint
           | Qt.WindowMinimizeButtonHint | Qt.WindowCloseButtonHint
           | (card.pinned ? Qt.WindowStaysOnTopHint : 0)

    function save() {
        if (!card.ready) return
        card.saveFailed = !storage.save(JSON.stringify(Object.assign(card.snapshot(), {pinned: card.pinned}), null, 2) + "\n")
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

    Connections {
        target: card.sync
        function onRequest(payload) { win.storage.synchronize(payload) }
    }
    Connections {
        target: win.storage
        function onSynchronized(response) { card.sync.receive(response) }
    }

    TodoCard {
        id: card
        ready: false
        desktopLayer: false
        anchors.centerIn: parent
        radius: 0
        onEdited: win.save()
        onRetry: win.save()
        onPinnedChanged: if (win.visible) win.save()
    }
}
