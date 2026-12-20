pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

ColumnLayout {
    id: root
    required property var host
    property alias entry: entry
    signal submit()
    signal dismiss()
    spacing: 5
    readonly property var pending: entry.text.split(/[\r\n\u2028\u2029]+/)
                                         .map(line => line.trim()).filter(line => line.length)
    readonly property bool tooLong: pending.some(line => line.length > 500)
    readonly property var preview: pending.length === 1 ? host.tasks.schedule.parse(pending[0]) : null

    function handleReturn(event) {
        if (event.modifiers & Qt.ShiftModifier || entry.inputMethodComposing) {
            event.accepted = false
            return
        }
        event.accepted = true
        submit()
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        enabled: root.host.ready

        ScrollView {
            id: composer
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredHeight: Math.min(92, Math.max(38, entry.contentHeight + 18))
            clip: true
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical.width: 4
            background: Rectangle {
                color: root.host.field
                radius: 8
                border.color: root.tooLong ? root.host.errorInk : entry.activeFocus ? root.host.accent : root.host.divider
            }

            TextArea {
                id: entry
                objectName: "entry"
                placeholderText: "Add a task…"
                Accessible.name: "New task"
                font.pixelSize: 14
                color: root.host.ink
                selectionColor: root.host.accent
                selectedTextColor: root.host.onAccent
                placeholderTextColor: root.host.muted
                leftPadding: 12
                rightPadding: 10
                topPadding: 9
                bottomPadding: 9
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.Wrap
                selectByMouse: true
                activeFocusOnTab: true
                background: null
                Keys.onReturnPressed: event => root.handleReturn(event)
                Keys.onEnterPressed: event => root.handleReturn(event)
                Keys.onEscapePressed: root.dismiss()
            }
        }

        Button {
            id: add
            objectName: "add"
            Layout.alignment: Qt.AlignBottom
            Layout.preferredWidth: root.pending.length > 1 ? Math.max(68, caption.implicitWidth + 18) : 38
            Layout.preferredHeight: 38
            enabled: !root.tooLong
            opacity: enabled ? 1 : 0.55
            Accessible.name: root.pending.length > 1 ? "Add " + root.pending.length + " tasks" : "Add task"
            onClicked: root.submit()
            background: Rectangle {
                radius: 8
                color: add.down ? Qt.darker(root.host.accent, 1.1)
                       : add.hovered || add.visualFocus ? Qt.lighter(root.host.accent, 1.1) : root.host.accent
            }
            contentItem: Item {
                Glyph {
                    anchors.centerIn: parent
                    visible: root.pending.length <= 1
                    glyph: "plus"
                    color: root.host.onAccent
                    size: 22
                }
                Text {
                    id: caption
                    objectName: "batchCount"
                    anchors.centerIn: parent
                    visible: root.pending.length > 1
                    text: "Add " + root.pending.length
                    color: root.host.onAccent
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: root.tooLong || !!root.preview?.due
        text: root.tooLong ? "Use up to 500 characters per task."
              : root.host.tasks.schedule.label(root.preview?.due, root.preview?.repeat)
        font.pixelSize: 12
        color: root.tooLong ? root.host.errorInk : root.host.accent
        wrapMode: Text.Wrap
    }
}
