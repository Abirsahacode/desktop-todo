pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: row
    required property int index
    required property var task
    required property var host
    readonly property string title: task?.title ?? ""
    readonly property bool done: task?.done ?? false
    readonly property bool starred: task?.starred ?? false
    readonly property bool editing: host.editingKey === task?.key
    readonly property bool expanded: host.menuKey === task?.key
    readonly property bool scheduling: expanded && host.scheduleKey === task?.key
    readonly property var calendar: host.tasks.schedule
    readonly property bool overdue: !done && calendar.overdue(task?.due)
    readonly property real topOffset: section.active ? 34 : 0
    readonly property real mainHeight: editing ? 42 : Math.max(41, details.implicitHeight + 16)
    height: topOffset + mainHeight + (expanded ? 34 : 0) + (scheduling ? dates.implicitHeight + 6 : 0)
    opacity: host.dragIndex === index ? 0.55 : 1
    onEditingChanged: {
        if (editing) {
            editor.text = host.draft
            editor.forceActiveFocus()
            editor.selectAll()
        }
    }
    onSchedulingChanged: if (scheduling) dates.load()
    Keys.onEscapePressed: {
        row.host.menuKey = -1
        toggle.forceActiveFocus()
    }

    Loader {
        id: section
        width: parent.width
        y: 4
        active: row.done && row.index === row.host.tasks.openCount
        sourceComponent: CompletedBar { host: row.host }
    }

    Rectangle {
        visible: row.index > 0
        width: parent.width
        height: 1
        color: row.host.divider
    }

    Rectangle {
        visible: row.host.dropIndex === row.index && row.index !== row.host.dragIndex
        width: parent.width
        height: 2
        y: row.host.dragIndex < row.index ? parent.height - height : 0
        color: row.host.accent
    }

    CheckBox {
        id: toggle
        objectName: "toggle" + row.index
        visible: !row.editing
        y: row.topOffset
        width: actions.x - 3
        height: row.mainHeight
        padding: 8
        leftPadding: 2
        checked: row.done
        nextCheckState: () => row.done ? Qt.Checked : Qt.Unchecked
        text: row.title
        Accessible.description: dateLabel.text
        onClicked: row.host.toggleTask(row.task)
        Keys.onPressed: event => {
            if (event.key === Qt.Key_F2) {
                row.host.startEdit(row.task, row.index)
                event.accepted = true
            } else if (event.modifiers & Qt.AltModifier
                       && (event.key === Qt.Key_Up || event.key === Qt.Key_Down)) {
                const dest = row.index + (event.key === Qt.Key_Up ? -1 : 1)
                const key = row.task.key
                row.host.tasks.move(row.index, dest)
                if (row.host.tasks.rows[dest]?.key === key)
                    row.host.focusRow(dest)
                event.accepted = true
            }
        }
        indicator: Rectangle {
            x: 2
            y: 11
            width: 18
            height: 18
            radius: 5
            color: row.done ? row.host.accent : toggle.hovered ? row.host.field : "transparent"
            border.width: toggle.visualFocus ? 2 : 1
            border.color: toggle.visualFocus || toggle.hovered ? row.host.ink : row.host.accent
            Glyph {
                anchors.centerIn: parent
                visible: row.done
                glyph: "check"
                color: row.host.onAccent
                size: 15
            }
        }
        contentItem: Column {
            id: details
            topPadding: 2
            spacing: 2
            Text {
                width: parent.width
                leftPadding: 29
                text: row.title
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.pixelSize: 14
                font.strikeout: row.done
                color: row.done ? row.host.muted : row.host.ink
            }
            TextAction {
                visible: !!row.task?.review
                objectName: "keepCopy" + row.index
                text: "Local copy · Sync separately"
                ink: row.host.accent
                onClicked: row.host.changeTask(row.task.key, {review: false})
            }
            Text {
                id: dateLabel
                width: parent.width
                leftPadding: 29
                visible: !!row.task?.due && (!row.done || !!row.task?.resume)
                text: !visible ? "" : row.task?.resume ? "Returns " + row.calendar.label(row.task.resume, "")
                    : (row.overdue ? "Overdue · " : "") + row.calendar.label(row.task?.due, row.task?.repeat)
                wrapMode: Text.Wrap
                font.pixelSize: 12
                color: row.overdue ? row.host.errorInk : row.host.muted
            }
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }

    function focusToggle() { toggle.forceActiveFocus() }

    TextField {
        id: editor
        objectName: "editor" + row.index
        visible: row.editing
        y: row.topOffset + 5
        height: 32
        width: actions.x - 6
        font.pixelSize: 14
        color: row.host.ink
        selectionColor: row.host.accent
        selectedTextColor: row.host.onAccent
        placeholderText: "Task name"
        placeholderTextColor: row.host.muted
        Accessible.name: "Edit task"
        selectByMouse: true
        maximumLength: Math.max(500, row.title.length)
        verticalAlignment: TextInput.AlignVCenter
        background: Rectangle {
            radius: 6
            color: row.host.field
            border.color: editor.text.trim() ? row.host.accent : row.host.errorInk
        }
        onTextChanged: if (row.editing) row.host.draft = text
        onAccepted: row.host.finishEdit()
        Keys.onEscapePressed: row.host.cancelEdit()
    }

    Row {
        id: actions
        anchors.right: parent.right
        anchors.rightMargin: 2
        y: row.topOffset + 6
        IconAction {
            objectName: "star" + row.index
            visible: !row.editing && !row.done
            glyph: "star"
            label: row.starred ? "Remove star" : "Star task"
            ink: row.starred ? row.host.starColor : Qt.alpha(row.host.muted, 0.76)
            solid: row.starred
            highlight: row.host.starColor
            onClicked: row.host.changeTask(row.task.key, {starred: !row.starred})
        }
        IconAction {
            objectName: "save" + row.index
            visible: row.editing
            glyph: "check"
            label: "Save edit"
            ink: row.host.accent
            onClicked: row.host.finishEdit()
        }
        IconAction {
            id: more
            objectName: (row.editing ? "cancel" : "more") + row.index
            glyph: row.editing ? "cross" : row.expanded ? "up" : "more"
            label: row.editing ? "Cancel edit" : row.done ? "Task options" : "Task options · Drag to reorder"
            ink: row.host.muted
            onClicked: {
                if (row.editing) row.host.cancelEdit()
                else row.host.toggleMenu(row.task, row.index)
            }

            DragHandler {
                id: drag
                enabled: !row.done && !row.editing
                target: null
                xAxis.enabled: false
                onActiveChanged: {
                    if (active) row.host.trackDrop(row.index, more.mapToItem(row.ListView.view, centroid.position).y)
                    else row.host.endDrop(true)
                }
                onTranslationChanged: {
                    if (active) row.host.trackDrop(row.index, more.mapToItem(row.ListView.view, centroid.position).y)
                }
            }
        }
    }

    Row {
        y: row.topOffset + row.mainHeight
        anchors.right: parent.right
        spacing: 4
        visible: row.expanded
        TextAction {
            objectName: "edit" + row.index
            text: "Edit"
            ink: row.host.accent
            onClicked: row.host.startEdit(row.task, row.index)
        }
        TextAction {
            objectName: "date" + row.index
            text: "Schedule"
            ink: row.host.accent
            onClicked: {
                row.host.scheduleKey = row.scheduling ? -1 : row.task.key
                row.host.reveal(row.index)
            }
        }
        TextAction {
            objectName: "focus" + row.index
            visible: !row.done
            text: row.task?.endsAt ? "Stop" : "Focus"
            ink: row.host.accent
            onClicked: {
                row.host.menuKey = -1
                row.host.tick()
                row.host.tasks.focus(row.task.endsAt ? -1 : row.task.key, row.host.minutes)
            }
        }
        TextAction {
            objectName: "remove" + row.index
            text: "Remove"
            ink: hovered ? row.host.errorInk : row.host.muted
            onClicked: row.host.removeTask(row.task.key)
        }
    }

    ColumnLayout {
        id: dates
        y: row.topOffset + row.mainHeight + 34
        width: parent.width
        visible: row.scheduling
        spacing: 3
        property string cadence: ""
        readonly property string due: dateField.text.trim()
        readonly property bool valid: due ? row.calendar.valid(due) : !cadence
        function load() {
            cadence = row.task?.repeat || ""
            dateField.text = row.task?.due || ""
            dateField.forceActiveFocus()
            dateField.selectAll()
        }
        function apply() {
            if (!valid) return
            row.host.tasks.setSchedule(row.task, due, cadence)
            row.host.menuKey = -1
        }
        RowLayout {
            Layout.fillWidth: true
            TextField {
                id: dateField
                objectName: "due" + row.index
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredHeight: 32
                placeholderText: "YYYY-MM-DD HH:MM"
                placeholderTextColor: row.host.muted
                font.pixelSize: 13
                color: row.host.ink
                selectionColor: row.host.accent
                selectedTextColor: row.host.onAccent
                Accessible.name: "Due date and optional time"
                background: Rectangle {
                    radius: 6
                    color: row.host.field
                    border.color: dates.valid ? row.host.accent : row.host.errorInk
                }
                onAccepted: dates.apply()
            }
            TextAction {
                objectName: "repeat" + row.index
                text: "↻  " + (dates.cadence === "daily" ? "Daily" : dates.cadence === "weekly" ? "Weekly" : "Once")
                Accessible.name: "Change repeat schedule. Currently " + (dates.cadence || "once")
                ink: row.host.accent
                onClicked: {
                    dates.cadence = dates.cadence === "daily" ? "weekly" : dates.cadence ? "" : "daily"
                    if (!dates.due && dates.cadence) dateField.text = row.calendar.today
                }
            }
        }
        Text {
            visible: !dates.valid
            text: "Use YYYY-MM-DD with optional HH:MM."
            color: row.host.errorInk
            font.pixelSize: 12
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 0
            TextAction {
                text: "Today"
                ink: row.host.muted
                onClicked: dateField.text = row.calendar.today + dates.due.slice(10)
            }
            TextAction {
                text: "Tomorrow"
                ink: row.host.muted
                onClicked: dateField.text = row.calendar.shift(row.calendar.today, 1) + dates.due.slice(10)
            }
            TextAction {
                text: "Clear"
                ink: row.host.muted
                onClicked: { dates.cadence = ""; dateField.clear() }
            }
            Item { Layout.fillWidth: true }
            TextAction {
                objectName: "applyDate" + row.index
                text: "Save"
                ink: row.host.accent
                enabled: dates.valid
                opacity: enabled ? 1 : 0.45
                onClicked: dates.apply()
            }
        }
    }
}
