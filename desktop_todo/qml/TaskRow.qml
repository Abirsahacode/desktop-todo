pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic

Item {
    id: row
    required property int index
    required property var task
    required property var host
    readonly property string title: task?.title ?? ""
    readonly property bool done: task?.done ?? false
    readonly property bool starred: task?.starred ?? false
    readonly property bool editing: host.editingKey === task?.key
    readonly property color starColor: "#efc57b"

    height: editing ? 42 : Math.max(39, toggle.implicitHeight)
    onEditingChanged: {
        if (editing) {
            editor.text = host.draft
            editor.forceActiveFocus()
            editor.selectAll()
        }
    }

    Rectangle {
        visible: row.index > 0
        width: parent.width
        height: 1
        color: "#18ffffff"
    }

    CheckBox {
        id: toggle
        objectName: "toggle" + row.index
        visible: !row.editing
        width: actions.x - 3
        height: parent.height
        padding: 8
        leftPadding: 2
        checked: row.done
        // The task model controls the check state, including filtered rows.
        nextCheckState: () => row.done ? Qt.Checked : Qt.Unchecked
        text: row.title
        onClicked: row.host.changeTask(row.task.key, {done: !row.done})
        Keys.onPressed: event => {
            if (event.key === Qt.Key_F2) {
                row.host.startEdit(row.task, row.index)
                event.accepted = true
            }
        }
        indicator: Rectangle {
            x: 2
            y: 10
            width: 18
            height: 18
            radius: 5
            color: row.done ? row.host.accent : toggle.hovered ? "#30b4cad1" : "transparent"
            border.width: toggle.visualFocus ? 2 : 1
            border.color: toggle.visualFocus || toggle.hovered ? "white" : row.host.accent
            Glyph {
                anchors.centerIn: parent
                visible: row.done
                glyph: "check"
                color: "#1b3036"
                size: 15
            }
        }
        contentItem: Text {
            leftPadding: 29
            text: row.title
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: 14
            font.strikeout: row.done
            color: row.done ? "#9daaad" : row.host.ink
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }

    TextField {
        id: editor
        objectName: "editor" + row.index
        visible: row.editing
        y: 5
        height: 32
        width: actions.x - 6
        font.pixelSize: 14
        color: row.host.ink
        selectionColor: row.host.accent
        selectedTextColor: "#1b3036"
        placeholderText: "Task name"
        placeholderTextColor: row.host.muted
        Accessible.name: "Edit task"
        selectByMouse: true
        maximumLength: Math.max(500, row.title.length)
        verticalAlignment: TextInput.AlignVCenter
        background: Rectangle {
            radius: 6
            color: "#1dffffff"
            border.color: editor.text.trim() ? row.host.accent : "#ffb4ab"
        }
        onTextChanged: if (row.editing) row.host.draft = text
        onAccepted: row.host.finishEdit()
        Keys.onEscapePressed: row.host.cancelEdit()
    }

    Row {
        id: actions
        anchors.right: parent.right
        anchors.rightMargin: 2
        y: row.editing ? 7 : 6

        IconAction {
            objectName: "star" + row.index
            visible: !row.editing
            glyph: "star"
            label: row.starred ? "Remove star" : "Star task"
            ink: row.starred ? row.starColor : "#99b1bec3"
            solid: row.starred
            highlight: row.starColor
            onClicked: row.host.changeTask(row.task.key, {starred: !row.starred})
        }
        IconAction {
            objectName: (row.editing ? "save" : "edit") + row.index
            glyph: row.editing ? "check" : "edit"
            label: row.editing ? "Save edit" : "Edit task"
            iconSize: row.editing ? 19 : 16
            ink: row.editing ? row.host.accent : "#a6b1bec3"
            onClicked: {
                if (row.editing) row.host.finishEdit()
                else row.host.startEdit(row.task, row.index)
            }
        }
        IconAction {
            objectName: (row.editing ? "cancel" : "remove") + row.index
            glyph: "cross"
            label: row.editing ? "Cancel edit" : "Remove task"
            Accessible.name: row.editing ? label : "Remove " + row.title
            ink: "#a6b1bec3"
            highlight: row.editing ? row.host.ink : "#ffb4ab"
            onClicked: {
                if (row.editing) row.host.cancelEdit()
                else row.host.removeTask(row.task.key)
            }
        }
    }
}
