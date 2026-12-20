pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic

ColumnLayout {
    id: pane
    required property var host
    readonly property var bridge: host.sync
    property bool confirmDisconnect: false
    property bool remember: Qt.platform.os === "linux"
    spacing: 9

    Connections {
        target: pane.bridge
        function onClearInput() {
            token.clear()
            pane.confirmDisconnect = false
        }
    }

    onVisibleChanged: if (!visible) {
        token.clear()
        bridge.preview = null
        confirmDisconnect = false
    }

    component Note: Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        font.pixelSize: 13
        color: pane.host.muted
    }
    component Action: TextAction {
        ink: pane.host.accent
        opacity: enabled ? 1 : 0.55
    }
    component Primary: Button {
        id: button
        Layout.fillWidth: true
        implicitHeight: 36
        opacity: enabled ? 1 : 0.55
        contentItem: Text {
            text: button.text
            font.pixelSize: 14
            font.weight: Font.DemiBold
            color: pane.host.onAccent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 8
            color: button.hovered ? Qt.lighter(pane.host.accent, 1.08) : pane.host.accent
            border.color: button.visualFocus ? pane.host.ink : "transparent"
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }
    RowLayout {
        Layout.fillWidth: true
        Glyph { glyph: "sync"; color: pane.host.accent; size: 18 }
        Note {
            text: "Todoist"
            font.pixelSize: 16
            font.weight: Font.DemiBold
            color: pane.host.ink
        }
        Action {
            objectName: "syncBack"
            text: "Back"
            onClicked: pane.bridge.page = false
        }
    }
    Note {
        visible: !!pane.bridge.error
        color: pane.host.errorInk
        text: pane.bridge.error
    }
    ColumnLayout {
        visible: !pane.bridge.connected
        Layout.fillWidth: true
        spacing: 8
        Note {
            text: "Sync tasks with a private Todoist project. Your layout and focus timer stay on this device."
        }
        TextField {
            id: token
            objectName: "syncToken"
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            placeholderText: "Todoist API token"
            Accessible.name: placeholderText
            color: pane.host.ink
            placeholderTextColor: pane.host.muted
            leftPadding: 10
            font.pixelSize: 14
            echoMode: TextInput.Password
            passwordMaskDelay: 0
            maximumLength: 1024
            inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
            enabled: !pane.bridge.busy
            onTextChanged: pane.bridge.preview = null
            onAccepted: if (text.trim()) pane.bridge.check(text)
            background: Rectangle {
                radius: 8
                color: pane.host.field
                border.color: token.activeFocus ? pane.host.accent : pane.host.divider
            }
        }
        Note {
            visible: !pane.bridge.preview
            text: "Find your token in Todoist under Settings → Integrations → Developer. It grants account-wide access."
            font.pixelSize: 12
        }
        Action {
            visible: !pane.bridge.preview
            text: "Open Todoist settings ↗"
            onClicked: Qt.openUrlExternally("https://app.todoist.com/app/settings/integrations/developer")
        }
        Note {
            visible: !!pane.bridge.preview
            color: pane.host.ink
            text: {
                const info = pane.bridge.preview
                if (!info) return ""
                return info.user + "  ·  " + (info.project ? "Use " : "Create ") + info.name
                         + "\n" + pane.host.tasks.openCount + " open here  ·  " + info.count + " in Todoist"
            }
        }
        Note {
            visible: !!pane.bridge.preview
            text: "Connect to merge both lists. Edits, completions and removal of open tasks sync both ways."
            font.pixelSize: 12
        }
        CheckBox {
            id: rememberCheck
            objectName: "rememberToken"
            visible: Qt.platform.os === "linux"
            padding: 0
            Layout.fillWidth: true
            text: "Remember in desktop keyring"
            checked: pane.remember
            enabled: !pane.bridge.busy
            onToggled: pane.remember = checked
            indicator: Rectangle {
                y: (parent.height - height) / 2
                width: 17
                height: 17
                radius: 5
                color: rememberCheck.checked ? pane.host.accent : pane.host.field
                border.color: rememberCheck.visualFocus ? pane.host.ink : pane.host.accent
                Glyph {
                    anchors.centerIn: parent
                    visible: rememberCheck.checked
                    glyph: "check"
                    color: pane.host.onAccent
                    size: 14
                }
            }
            contentItem: Note {
                leftPadding: 26
                text: rememberCheck.text
                verticalAlignment: Text.AlignVCenter
            }
        }
        Note {
            visible: !pane.remember
            text: "Session only. Reconnect after restart."
            font.pixelSize: 12
        }
        Primary {
            objectName: "syncConnect"
            enabled: !pane.bridge.busy && !!token.text.trim() && pane.host.ready && !pane.host.saveFailed
            text: pane.bridge.busy ? pane.bridge.status : pane.bridge.preview ? "Connect and sync" : "Preview sync"
            onClicked: {
                if (pane.bridge.preview) pane.bridge.connectAccount(token.text, pane.remember)
                else pane.bridge.check(token.text)
            }
        }
    }
    ColumnLayout {
        visible: pane.bridge.connected
        Layout.fillWidth: true
        spacing: 9
        Note {
            text: pane.bridge.state?.name ?? ""
            font.weight: Font.DemiBold
            color: pane.host.ink
        }
        Note {
            text: pane.bridge.status + (pane.bridge.state?.remember ? "" : "  ·  Session only")
        }
        Note {
            visible: pane.host.tasks.reviews > 0
            text: "Conflicting edits were kept as local copies. Sync a copy separately or remove it from your list."
            color: pane.host.starColor
        }
        RowLayout {
            Layout.fillWidth: true
            Note { text: "Check for updates" }
            Action {
                objectName: "syncInterval"
                text: pane.bridge.seconds === 300 ? "5 min" : pane.bridge.seconds + " sec"
                onClicked: {
                    const old = pane.bridge.seconds
                    pane.bridge.seconds = old === 30 ? 60 : old === 60 ? 300 : 30
                    pane.host.edited()
                    pane.bridge.schedule(500)
                }
            }
        }
        Primary {
            objectName: "syncNow"
            text: pane.bridge.paused ? "Resume sync" : pane.bridge.busy ? "Syncing…" : "Sync now"
            enabled: !pane.bridge.busy && !pane.host.saveFailed
            onClicked: pane.bridge.paused ? pane.bridge.setPaused(false) : pane.bridge.run(true)
        }
        Note {
            visible: pane.confirmDisconnect
            text: "Disconnect and forget the saved token? Both lists and their matching IDs will be kept."
        }
        RowLayout {
            Layout.fillWidth: true
            enabled: !pane.bridge.busy
            Action {
                objectName: "syncPause"
                text: pane.confirmDisconnect ? "Cancel" : "Pause"
                visible: pane.confirmDisconnect || !pane.bridge.paused
                onClicked: {
                    if (pane.confirmDisconnect) pane.confirmDisconnect = false
                    else pane.bridge.setPaused(true)
                }
            }
            Item { Layout.fillWidth: true }
            Action {
                objectName: "syncDisconnect"
                text: pane.confirmDisconnect ? "Confirm disconnect" : "Disconnect"
                ink: pane.confirmDisconnect ? pane.host.errorInk : pane.host.muted
                onClicked: {
                    if (pane.confirmDisconnect) pane.bridge.disconnectAccount()
                    else pane.confirmDisconnect = true
                }
            }
        }
    }
}
