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
    signal retry()
    signal moveTo(real left, real top)
    signal moved()

    implicitWidth: 352
    implicitHeight: body.implicitHeight + 28
    radius: 12
    color: "#d0000000"

    TaskList { id: modelTasks }

    function restore(text) {
        try {
            const state = JSON.parse(text)
            if (state.version !== undefined && state.version !== 1)
                throw new Error("Unsupported file version")
            modelTasks.restore(state.tasks)
            ready = true
            return state
        } catch (e) {
            ready = false
            loadError = "Couldn’t load the list. Your file is unchanged."
            return null
        }
    }

    function submit() {
        if (!ready) return
        if (modelTasks.add(entry.text)) {
            entry.clear()
            Qt.callLater(() => list.positionViewAtEnd())
        }
        entry.forceActiveFocus()
    }

    Timer {
        id: undoTimer
        property var removed
        property int row
        interval: 6000
        onTriggered: removed = null
    }

    ColumnLayout {
        id: body
        x: 16
        y: 14
        width: parent.width - 32
        spacing: 10

        Item {
            Layout.fillWidth: true
            implicitHeight: 24

            RowLayout {
                anchors.fill: parent
                spacing: 8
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
                Item { Layout.fillWidth: true }
                Text {
                    objectName: "progress"
                    visible: modelTasks.count > 0
                    text: modelTasks.completed === modelTasks.count ? "All done" : modelTasks.completed + " of " + modelTasks.count + " done"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: modelTasks.completed === modelTasks.count ? card.accent : card.muted
                }
                Button {
                    id: pin
                    objectName: "pin"
                    visible: !card.desktopLayer
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 26
                    padding: 0
                    Accessible.name: card.pinned ? "Unpin from top" : "Keep on top"
                    ToolTip.visible: hovered
                    ToolTip.text: pin.Accessible.name
                    ToolTip.delay: 450
                    checkable: true
                    checked: card.pinned
                    onToggled: card.pinned = checked
                    background: Rectangle {
                        radius: 6
                        color: pin.checked ? card.accent : pin.hovered || pin.visualFocus ? "#25ffffff" : "transparent"
                    }
                    contentItem: Glyph {
                        glyph: "pin"
                        size: 17
                        color: pin.checked ? "#1b3036" : card.muted
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
                Glyph {
                    visible: card.desktopLayer
                    glyph: "grip"
                    size: 18
                    color: dragArea.containsMouse ? card.ink : "#88bcc6c9"
                }
            }

            MouseArea {
                id: dragArea
                enabled: card.desktopLayer
                objectName: "handle"
                anchors.fill: parent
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

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            enabled: card.ready

            TextField {
                id: entry
                objectName: "entry"
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredHeight: 38
                placeholderText: "Add a task…"
                Accessible.name: "New task"
                font.pixelSize: 14
                color: card.ink
                selectionColor: card.accent
                selectedTextColor: "#1b3036"
                placeholderTextColor: card.muted
                maximumLength: 500
                leftPadding: 12
                rightPadding: 10
                verticalAlignment: TextInput.AlignVCenter
                selectByMouse: true
                background: Rectangle {
                    color: "#1dffffff"
                    radius: 8
                    border.color: entry.activeFocus ? card.accent : "#20ffffff"
                }
                onAccepted: card.submit()
                Keys.onEscapePressed: focus = false
            }

            Button {
                id: add
                objectName: "add"
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38
                Accessible.name: "Add task"
                onClicked: card.submit()
                background: Rectangle {
                    radius: 8
                    color: add.down ? "#96b4bd" : add.hovered || add.visualFocus ? "#d4e7ec" : card.accent
                }
                contentItem: Glyph {
                    glyph: "plus"
                    size: 22
                    color: "#1b3036"
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }
        }

        ListView {
            id: list
            objectName: "list"
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 246)
            visible: count > 0
            enabled: card.ready
            clip: true
            model: modelTasks
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { width: 4 }

            delegate: Item {
                id: row
                required property int index
                required property string title
                required property bool done
                width: list.width
                height: Math.max(38, toggle.implicitHeight)

                Rectangle {
                    visible: row.index > 0
                    width: parent.width
                    height: 1
                    color: "#18ffffff"
                }

                CheckBox {
                    id: toggle
                    objectName: "toggle" + row.index
                    width: parent.width - 36
                    height: parent.height
                    padding: 7
                    leftPadding: 2
                    checked: row.done
                    text: row.title
                    onClicked: if (row.index >= 0) modelTasks.toggle(row.index)
                    indicator: Rectangle {
                        x: 2
                        y: 10
                        width: 18
                        height: 18
                        radius: 5
                        color: row.done ? card.accent : toggle.hovered ? "#30b4cad1" : "transparent"
                        border.width: toggle.visualFocus ? 2 : 1
                        border.color: toggle.visualFocus || toggle.hovered ? "white" : card.accent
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
                        color: row.done ? "#9daaad" : card.ink
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }

                Button {
                    id: removeButton
                    objectName: "remove" + row.index
                    x: parent.width - 32
                    y: 4
                    width: 30
                    height: 30
                    Accessible.name: "Remove " + row.title
                    onClicked: {
                        if (row.index < 0) return
                        undoTimer.row = row.index
                        undoTimer.removed = modelTasks.take(row.index)
                        undoTimer.restart()
                    }
                    background: Rectangle {
                        radius: 7
                        color: removeButton.hovered || removeButton.visualFocus ? "#25ffffff" : "transparent"
                    }
                    contentItem: Glyph {
                        glyph: "cross"
                        size: 16
                        color: removeButton.hovered ? "#ffb4ab" : "#99bcc6c9"
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: undoTimer.running || card.saveFailed || card.loadError !== ""
            Text {
                Layout.fillWidth: true
                text: card.loadError || (card.saveFailed ? "Changes not saved" : "Task removed")
                color: card.saveFailed || card.loadError ? "#ffb4ab" : card.muted
                font.pixelSize: 13
                wrapMode: Text.Wrap
            }
            Button {
                id: action
                objectName: "action"
                visible: !card.loadError
                text: card.saveFailed ? "Retry" : "Undo"
                onClicked: {
                    if (card.saveFailed) {
                        card.retry()
                    } else {
                        modelTasks.undo(undoTimer.row, undoTimer.removed)
                        list.positionViewAtIndex(undoTimer.row, ListView.Contain)
                        undoTimer.stop()
                        undoTimer.removed = null
                    }
                }
                background: Rectangle {
                    radius: 6
                    color: action.hovered || action.visualFocus ? "#25ffffff" : "transparent"
                }
                contentItem: Text {
                    text: action.text
                    color: card.accent
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }
        }
    }
}
