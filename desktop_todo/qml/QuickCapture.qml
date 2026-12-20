pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: popup
    required property var host
    signal dismissed()
    implicitHeight: content.implicitHeight + 28
    color: host.surface
    border.color: host.divider
    radius: 14

    function activate() { input.entry.forceActiveFocus() }
    function dismiss() {
        input.entry.clear()
        dismissed()
    }

    Keys.onEscapePressed: dismiss()
    ColumnLayout {
        id: content
        x: 16
        y: 14
        width: parent.width - 32
        spacing: 10
        RowLayout {
            Glyph { glyph: "list"; size: 21; color: popup.host.accent }
            Text {
                Layout.fillWidth: true
                text: "Quick capture"
                color: popup.host.ink
                font.pixelSize: 16
                font.weight: Font.DemiBold
            }
            IconAction {
                glyph: "cross"
                ink: popup.host.muted
                label: "Close capture"
                onClicked: popup.dismiss()
            }
        }
        Composer {
            id: input
            host: popup.host
            Layout.fillWidth: true
            onDismiss: popup.dismiss()
            onSubmit: {
                if (!popup.host.ready || !pending.length || tooLong || popup.host.saveFailed) return
                popup.host.tasks.add(pending)
                popup.dismiss()
            }
        }
        Text {
            Layout.fillWidth: true
            text: popup.host.loadError || (popup.host.saveFailed ? "Retry saving in the widget before adding tasks."
                  : "Enter to add    ·    Shift+Enter for another task    ·    Esc to close")
            wrapMode: Text.Wrap
            font.pixelSize: 12
            color: popup.host.saveFailed || popup.host.loadError ? popup.host.errorInk : popup.host.muted
        }
    }
}
