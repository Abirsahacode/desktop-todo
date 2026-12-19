pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Rectangle {
    id: card
    objectName: "card"

    readonly property color accent: "#b4cad1"
    readonly property color ink: "#e5e4e5"
    readonly property color muted: "#bcc6c9"
    property bool desktopLayer: true
    property bool pinned: false
    property alias tasks: modelTasks
    property bool ready: true
    property bool saveFailed: false
    property string loadError: ""
    property bool collapsed: false
    property int editingKey: -1
    property string draft: ""
    readonly property var pending: entry.text.split(/[\r\n\u2028\u2029]+/)
                                         .map(line => line.trim()).filter(line => line.length)
    readonly property bool tooLong: pending.some(line => line.length > 500)
    signal edited()
    signal retry()
    signal moveTo(real left, real top)
    signal moved()

    implicitWidth: 352
    implicitHeight: body.implicitHeight + 28
    radius: 12
    color: "#d0000000"

    TaskList {
        id: modelTasks
        onEdited: card.edited()
    }

    function snapshot() {
        return {version: 1, tasks: modelTasks.snapshot(), collapsed,
                hideCompleted: modelTasks.hideCompleted}
    }

    function restore(text) {
        try {
            const state = JSON.parse(text)
            if (state.version !== undefined && state.version !== 1)
                throw new Error("Unsupported file version")
            modelTasks.restore(state.tasks)
            modelTasks.hideCompleted = state.hideCompleted === true
            collapsed = state.collapsed === true
            ready = true
            return state
        } catch (e) {
            ready = false
            loadError = "Couldn’t load the list. Your file is unchanged."
            return null
        }
    }

    function handleReturn(event) {
        if (event.modifiers & Qt.ShiftModifier || entry.inputMethodComposing) {
            event.accepted = false
            return
        }
        event.accepted = true
        submit()
    }

    function focusEntry() {
        if (collapsed) {
            collapsed = false
            edited()
        }
        entry.forceActiveFocus()
    }

    function submit() {
        if (!ready || !finishEdit()) return
        if (pending.length && !tooLong) {
            const firstNew = modelTasks.rows.length
            modelTasks.add(pending)
            entry.clear()
            Qt.callLater(() => {
                list.forceLayout()
                list.positionViewAtIndex(firstNew, ListView.Contain)
            })
        }
        focusEntry()
    }

    function startEdit(task, index) {
        if (!finishEdit()) return
        list.currentIndex = index
        list.positionViewAtIndex(index, ListView.Contain)
        draft = task.title
        editingKey = task.key
    }

    function cancelEdit() {
        editingKey = -1
        draft = ""
    }

    function finishEdit() {
        if (editingKey < 0) return true
        if (!modelTasks.rename(editingKey, draft)) return false
        cancelEdit()
        return true
    }

    function changeTask(key, changes) {
        if (!finishEdit()) return
        modelTasks.update(key, changes)
        if (changes.starred === true) {
            const index = modelTasks.rows.findIndex(t => t.key === key)
            Qt.callLater(() => list.positionViewAtIndex(index, ListView.Contain))
        }
    }

    function removeTask(key) {
        if (!finishEdit()) return
        const removed = modelTasks.removeMatching(t => key === null ? t.done : t.key === key)
        if (!removed.length) return
        undoTimer.batches = undoTimer.batches.concat([removed])
        undoTimer.restart()
    }

    function undoRemoval() {
        if (!finishEdit() || !undoTimer.running) return
        const removed = undoTimer.last
        modelTasks.undo(removed)
        undoTimer.batches = undoTimer.batches.slice(0, -1)
        if (undoTimer.batches.length) undoTimer.restart()
        else undoTimer.stop()
        const index = modelTasks.rows.findIndex(t => t.key === removed[0].key)
        if (index >= 0) Qt.callLater(() => list.positionViewAtIndex(index, ListView.Contain))
    }

    Timer {
        id: undoTimer
        property var batches: []
        readonly property var last: batches[batches.length - 1] ?? []
        interval: 8000
        onTriggered: batches = []
    }

    Shortcut {
        sequence: "Ctrl+N"
        enabled: card.ready
        onActivated: if (card.finishEdit()) card.focusEntry()
    }

    ColumnLayout {
        id: body
        x: 16
        y: 14
        width: parent.width - 32
        spacing: 10

        Item {
            Layout.fillWidth: true
            implicitHeight: 26

            RowLayout {
                id: heading
                anchors.left: parent.left
                anchors.right: headerActions.left
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height
                spacing: 7
                Glyph {
                    glyph: "list"
                    size: 22
                    color: card.accent
                }
                Text {
                    text: "To-do"
                    font.pixelSize: 17
                    font.weight: Font.Bold
                    color: card.ink
                }
                Glyph {
                    visible: card.desktopLayer
                    glyph: "grip"
                    size: 16
                    color: dragArea.containsMouse ? card.ink : "#7abcc6c9"
                }
                Item { Layout.fillWidth: true }
                Text {
                    objectName: "progress"
                    visible: modelTasks.count > 0
                    text: modelTasks.completed === modelTasks.count ? "All done"
                          : modelTasks.completed + " of " + modelTasks.count + " done"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: modelTasks.completed === modelTasks.count ? card.accent : card.muted
                    Layout.rightMargin: 4
                }
            }

            Row {
                id: headerActions
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                IconAction {
                    objectName: "pin"
                    visible: !card.desktopLayer
                    glyph: "pin"
                    label: card.pinned ? "Unpin from top" : "Keep on top"
                    checkable: true
                    checked: card.pinned
                    onToggled: card.pinned = checked
                    fill: checked ? card.accent : "transparent"
                    ink: checked ? "#1b3036" : card.muted
                }
                IconAction {
                    objectName: "collapse"
                    enabled: card.ready
                    glyph: card.collapsed ? "down" : "up"
                    iconSize: 19
                    label: card.collapsed ? "Expand list" : "Collapse list"
                    onClicked: {
                        if (!card.finishEdit()) return
                        card.collapsed = !card.collapsed
                        card.edited()
                    }
                }
            }

            MouseArea {
                id: dragArea
                enabled: card.desktopLayer && card.ready
                objectName: "handle"
                anchors.fill: heading
                hoverEnabled: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property point grab
                property bool moving: false

                function track(mouse) {
                    // Measure in the stationary parent, keeping the same point
                    // on the card under the pointer even after hitting an edge.
                    const pointer = mapToItem(card.parent, mouse.x, mouse.y)
                    const left = pointer.x - grab.x
                    const top = pointer.y - grab.y
                    if (!moving && Math.hypot(left - card.x, top - card.y) < 3)
                        return
                    moving = true
                    card.moveTo(left, top)
                }

                function finish() {
                    if (!moving) return
                    moving = false
                    card.moved()
                }

                onPressed: mouse => {
                    grab = mapToItem(card, mouse.x, mouse.y)
                    moving = false
                }
                onPositionChanged: mouse => { if (pressed) track(mouse) }
                onReleased: mouse => {
                    track(mouse)
                    finish()
                }
                onCanceled: finish()
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 2
            radius: 1
            visible: modelTasks.count > 0
            color: "#23b4cad1"
            Rectangle {
                color: card.accent
                radius: 1
                height: parent.height
                width: parent.width * modelTasks.completed / Math.max(1, modelTasks.count)
                Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            enabled: card.ready
            visible: !card.collapsed

            ScrollView {
                id: composer
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredHeight: Math.min(92, Math.max(38, entry.contentHeight + 18))
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical.width: 4
                background: Rectangle {
                    color: "#1dffffff"
                    radius: 8
                    border.color: card.tooLong ? "#ffb4ab" : entry.activeFocus ? card.accent : "#20ffffff"
                }

                TextArea {
                    id: entry
                    objectName: "entry"
                    placeholderText: "Add a task…"
                    Accessible.name: "New task"
                    font.pixelSize: 14
                    color: card.ink
                    selectionColor: card.accent
                    selectedTextColor: "#1b3036"
                    placeholderTextColor: card.muted
                    leftPadding: 12
                    rightPadding: 10
                    topPadding: 9
                    bottomPadding: 9
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    activeFocusOnTab: true
                    background: null
                    Keys.onReturnPressed: event => card.handleReturn(event)
                    Keys.onEnterPressed: event => card.handleReturn(event)
                    Keys.onEscapePressed: focus = false
                }
            }

            Button {
                id: add
                objectName: "add"
                Layout.alignment: Qt.AlignBottom
                Layout.preferredWidth: card.pending.length > 1 ? Math.max(68, caption.implicitWidth + 18) : 38
                Layout.preferredHeight: 38
                enabled: !card.tooLong
                opacity: enabled ? 1 : 0.55
                Accessible.name: card.pending.length > 1 ? "Add " + card.pending.length + " tasks" : "Add task"
                onClicked: card.submit()
                background: Rectangle {
                    radius: 8
                    color: add.down ? "#96b4bd" : add.hovered || add.visualFocus ? "#d4e7ec" : card.accent
                }
                contentItem: Item {
                    Glyph {
                        anchors.centerIn: parent
                        visible: card.pending.length <= 1
                        glyph: "plus"
                        color: "#1b3036"
                        size: 22
                    }
                    Text {
                        id: caption
                        objectName: "batchCount"
                        anchors.centerIn: parent
                        visible: card.pending.length > 1
                        text: "Add " + card.pending.length
                        color: "#1b3036"
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }
        }

        Text {
            Layout.fillWidth: true
            visible: !card.collapsed && card.tooLong
            text: "Use up to 500 characters per task."
            font.pixelSize: 13
            color: "#ffb4ab"
        }

        ListView {
            id: list
            objectName: "list"
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 246)
            visible: count > 0 && !card.collapsed
            enabled: card.ready
            clip: true
            // Keep delegates and scroll position stable when a row changes.
            model: modelTasks.rows.length
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { width: 4 }
            delegate: TaskRow {
                width: list.width
                host: card
                task: modelTasks.rows[index]
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: card.saveFailed || card.loadError !== "" || (!card.collapsed && undoTimer.running)
            Text {
                Layout.fillWidth: true
                text: card.loadError || (card.saveFailed ? "Changes not saved"
                      : undoTimer.last.length > 1 ? undoTimer.last.length + " tasks removed" : "Task removed")
                color: card.saveFailed || card.loadError ? "#ffb4ab" : card.muted
                font.pixelSize: 13
                wrapMode: Text.Wrap
            }
            TextAction {
                objectName: "action"
                visible: !card.loadError
                text: card.saveFailed ? "Retry" : "Undo"
                onClicked: card.saveFailed ? card.retry() : card.undoRemoval()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: modelTasks.completed > 0 && !undoTimer.running && !card.collapsed
                     && !card.saveFailed && card.ready
            TextAction {
                objectName: "filter"
                text: modelTasks.hideCompleted ? "Show done (" + modelTasks.completed + ")" : "Hide done"
                onClicked: {
                    if (!card.finishEdit()) return
                    modelTasks.hideCompleted = !modelTasks.hideCompleted
                    card.edited()
                }
            }
            Item { Layout.fillWidth: true }
            TextAction {
                objectName: "clearDone"
                text: "Clear done"
                ink: hovered ? "#ffb4ab" : card.muted
                onClicked: card.removeTask(null)
            }
        }
    }
}
