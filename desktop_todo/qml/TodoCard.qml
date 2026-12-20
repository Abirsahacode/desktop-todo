pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Rectangle {
    id: card
    objectName: "card"

    property var theme: null
    property bool followTheme: true
    readonly property var colors: followTheme && theme ? theme : ({})
    readonly property color accent: colors.accent || "#b4cad1"
    readonly property color onAccent: colors.onAccent || "#1b3036"
    readonly property color ink: colors.ink || "#e5e4e5"
    readonly property color muted: colors.muted || "#bcc6c9"
    readonly property color surface: colors.surface || "#0b1012"
    readonly property bool light: surface.hslLightness > 0.5
    readonly property color starColor: light ? "#935700" : "#efc57b"
    readonly property color errorInk: light ? "#a62820" : "#ffb4ab"
    readonly property color field: Qt.alpha(ink, 0.11)
    readonly property color divider: Qt.alpha(ink, 0.14)
    property int cardWidth: 352
    property int listHeight: 246
    property int alpha: 90
    property int minutes: 25
    property bool settingsOpen: false
    onSettingsOpenChanged: if (!settingsOpen) controller.page = false
    property int menuKey: -1
    property int scheduleKey: -1
    property int dropIndex: -1
    property int dragIndex: -1
    property real dragY: 0
    readonly property var nextTask: modelTasks.nextTask
    readonly property var focusTask: modelTasks.focusTask
    readonly property int seconds: focusTask ? Math.max(0, Math.ceil((focusTask.endsAt - modelTasks.schedule.now) / 1000)) : 0
    signal focusFinished()
    property bool desktopLayer: true
    property bool pinned: false
    property alias tasks: modelTasks
    property alias sync: controller
    readonly property bool editingList: editingKey >= 0 || menuKey >= 0 || dragIndex >= 0 || undoTimer.running
    SyncController {
        id: controller
        host: card
    }
    property bool ready: true
    property bool saveFailed: false
    property string loadError: ""
    property bool collapsed: false
    property int editingKey: -1
    property string draft: ""
    signal edited()
    signal retry()
    signal moveTo(real left, real top)
    signal moved()

    implicitWidth: cardWidth
    implicitHeight: body.implicitHeight + 28
    radius: 12
    color: Qt.alpha(surface, alpha / 100)

    TaskList {
        id: modelTasks
        onEdited: {
            controller.changed()
            card.edited()
        }
    }

    function snapshot() {
        const saved = {version: 2, cardWidth, listHeight, alpha, minutes, followTheme,
                       tasks: modelTasks.snapshot(), collapsed, hideCompleted: modelTasks.hideCompleted}
        if (controller.state) {
            saved.version = 3
            saved.todoist = controller.snapshot()
        }
        return saved
    }

    function loadPreferences(state) {
        function option(n, fallback, min, max) {
            return Number.isInteger(n) && n >= min && n <= max ? n : fallback
        }
        cardWidth = option(state.cardWidth, 352, 312, 592)
        listHeight = option(state.listHeight, 246, 186, 486)
        alpha = option(state.alpha, 90, 55, 100)
        minutes = option(state.minutes, 25, 5, 60)
        followTheme = state.followTheme !== false
    }

    function restore(text) {
        try {
            const state = JSON.parse(text)
            if (state.version !== undefined && ![1, 2, 3].includes(state.version))
                throw new Error("Unsupported file version")
            if (state.version === 3) {
                controller.restore(state.todoist)
                modelTasks.linked = true
            }
            modelTasks.restore(state.tasks)
            loadPreferences(state)
            modelTasks.hideCompleted = state.hideCompleted !== false
            collapsed = state.collapsed === true
            ready = true
            Qt.callLater(tick)
            controller.schedule(1500)
            return state
        } catch (e) {
            ready = false
            loadError = "Couldn’t load the list. Your file is unchanged."
            return null
        }
    }

    function tick() {
        if (!ready) return
        const wasRunning = seconds > 0
        modelTasks.refresh(Date.now())
        if (wasRunning && focusTask && seconds === 0) focusFinished()
    }

    Timer {
        interval: card.focusTask && card.seconds > 0 ? 1000 : 15000
        running: card.ready
        repeat: true
        onTriggered: card.tick()
    }

    function focusEntry() {
        settingsOpen = false
        menuKey = -1
        if (collapsed) {
            collapsed = false
            edited()
        }
        composer.entry.forceActiveFocus()
    }

    function submit() {
        if (!ready || !finishEdit()) return
        if (composer.pending.length && !composer.tooLong) {
            const firstNew = modelTasks.openCount
            modelTasks.add(composer.pending)
            composer.entry.clear()
            Qt.callLater(() => {
                list.forceLayout()
                list.positionViewAtIndex(firstNew, ListView.Contain)
            })
        }
        focusEntry()
    }

    function focusRow(index) {
        list.positionViewAtIndex(index, ListView.Contain)
        Qt.callLater(() => list.itemAtIndex(index)?.focusToggle())
    }

    function reveal(index) {
        Qt.callLater(() => {
            list.forceLayout()
            if (index >= 0 && index < list.count) list.positionViewAtIndex(index, ListView.Contain)
        })
    }

    function toggleMenu(task, index) {
        if (!finishEdit()) return
        scheduleKey = -1
        menuKey = menuKey === task.key ? -1 : task.key
        if (menuKey >= 0) reveal(index)
    }

    function startEdit(task, index) {
        menuKey = -1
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
        menuKey = -1
        modelTasks.update(key, changes)
        if (changes.starred === true) {
            const index = modelTasks.rows.findIndex(t => t.key === key)
            Qt.callLater(() => list.positionViewAtIndex(index, ListView.Contain))
        }
    }

    function toggleTask(task) {
        if (!task || !finishEdit()) return
        menuKey = -1
        undoTimer.batches = undoTimer.batches.filter(batch => batch.toggle?.key !== task.key)
        if (!undoTimer.batches.length) undoTimer.stop()
        modelTasks.toggle(task)
        if (!task.done && (collapsed || modelTasks.hideCompleted || task.repeat)) {
            undoTimer.batches = undoTimer.batches.concat([{toggle: task}])
            undoTimer.restart()
        }
    }

    function removeTask(key) {
        if (!finishEdit()) return
        menuKey = -1
        const matches = t => key === null ? t.done && !t.repeat : t.key === key
        for (const task of modelTasks.items) if (matches(task)) controller.remove(task)
        const removed = modelTasks.removeMatching(matches)
        if (!removed.length) return
        undoTimer.batches = undoTimer.batches.concat([removed])
        undoTimer.restart()
    }

    function undoRemoval() {
        if (!finishEdit() || !undoTimer.running) return
        const removed = undoTimer.last
        if (removed.toggle) {
            const prev = removed.toggle
            modelTasks.update(prev.key, {done: false, resume: ""})
        } else {
            for (const entry of removed) controller.restoreRemoved(entry.task.uid)
            modelTasks.undo(removed)
        }
        undoTimer.batches = undoTimer.batches.slice(0, -1)
        if (undoTimer.batches.length) undoTimer.restart()
        else undoTimer.stop()
        const index = modelTasks.rows.findIndex(t => t.key === (removed.toggle ?? removed[0].task).key)
        if (index >= 0) Qt.callLater(() => list.positionViewAtIndex(index, ListView.Contain))
    }

    Timer {
        id: undoTimer
        property var batches: []
        readonly property var last: batches[batches.length - 1] ?? []
        interval: 8000
        onTriggered: batches = []
    }

    function trackDrop(index, y) {
        dragIndex = index
        dragY = y
        const dest = list.indexAt(1, list.contentY + Math.min(list.height - 1, Math.max(0, y)))
        const source = modelTasks.rows[index], target = modelTasks.rows[dest]
        dropIndex = source && target && !target.done && source.starred === target.starred ? dest : -1
    }

    function endDrop(commit) {
        if (commit && dropIndex >= 0) modelTasks.move(dragIndex, dropIndex)
        dragIndex = dropIndex = -1
    }

    Timer {
        running: card.dragIndex >= 0 && (card.dragY < 14 || card.dragY > list.height - 14)
        interval: 45
        repeat: true
        onTriggered: {
            const maxY = list.originY + list.contentHeight - list.height
            list.contentY = Math.max(list.originY, Math.min(maxY, list.contentY + (card.dragY < 14 ? -9 : 9)))
            card.trackDrop(card.dragIndex, card.dragY)
        }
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
                spacing: 6
                CheckBox {
                    id: upNext
                    objectName: "upNext"
                    visible: card.collapsed && !!card.nextTask
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    padding: 0
                    text: card.nextTask?.title ?? ""
                    Accessible.name: text
                    nextCheckState: () => Qt.Unchecked
                    onClicked: card.toggleTask(card.nextTask)
                    indicator: Rectangle {
                        width: 18
                        height: 18
                        y: (parent.height - height) / 2
                        radius: 5
                        color: upNext.hovered ? card.field : "transparent"
                        border.color: upNext.visualFocus ? card.ink : card.accent
                        border.width: upNext.visualFocus ? 2 : 1
                    }
                    contentItem: Text {
                        leftPadding: 27
                        text: upNext.text
                        textFormat: Text.PlainText
                        color: card.ink
                        font.pixelSize: 14
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                    }
                    ToolTip.visible: hovered
                    ToolTip.text: text
                    ToolTip.delay: 600
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
                Glyph {
                    visible: upNext.visible && !!card.nextTask?.starred
                    glyph: "star"
                    size: 16
                    solid: true
                    color: card.starColor
                }
                Glyph {
                    visible: !upNext.visible && !(controller.connected && card.width < 350)
                    glyph: "list"
                    size: 22
                    color: card.accent
                }
                Text {
                    visible: !upNext.visible
                    text: card.settingsOpen ? "Settings" : "To-do"
                    font.pixelSize: 17
                    font.weight: Font.Bold
                    color: card.ink
                }
                Glyph {
                    id: grip
                    visible: card.desktopLayer
                    glyph: "grip"
                    size: 16
                    color: dragArea.containsMouse ? card.ink : Qt.alpha(card.muted, 0.65)
                }
                Item { Layout.fillWidth: true; visible: !upNext.visible }
                Text {
                    objectName: "progress"
                    visible: modelTasks.count > 0 && !card.settingsOpen
                    text: upNext.visible ? modelTasks.openCount + " left"
                          : modelTasks.completed === modelTasks.count ? "All done"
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
                    ink: checked ? card.onAccent : card.muted
                }
                IconAction {
                    objectName: "syncIndicator"
                    visible: controller.connected && !card.settingsOpen && !card.collapsed
                    glyph: controller.error || modelTasks.reviews ? "alert" : "sync"
                    label: controller.error || controller.status
                    ink: controller.error || modelTasks.reviews ? card.errorInk : card.accent
                    iconSize: 16
                    onClicked: {
                        if (!card.finishEdit()) return
                        card.menuKey = -1
                        card.settingsOpen = true
                        controller.page = true
                    }
                }
                IconAction {
                    objectName: "preferences"
                    visible: !card.collapsed
                    enabled: card.ready
                    glyph: card.settingsOpen ? "check" : "settings"
                    label: card.settingsOpen ? "Close settings" : "Widget settings"
                    ink: card.muted
                    onClicked: {
                        if (!card.finishEdit()) return
                        card.menuKey = -1
                        card.settingsOpen = !card.settingsOpen
                    }
                }
                IconAction {
                    objectName: "collapse"
                    enabled: card.ready
                    glyph: card.collapsed ? "down" : "up"
                    ink: card.muted
                    iconSize: 19
                    label: card.collapsed ? "Expand list" : "Collapse list"
                    onClicked: {
                        if (!card.finishEdit()) return
                        card.menuKey = -1
                        card.settingsOpen = false
                        card.collapsed = !card.collapsed
                        card.edited()
                    }
                }
            }

            MouseArea {
                id: dragArea
                enabled: card.desktopLayer && card.ready
                objectName: "handle"
                x: upNext.visible ? grip.x : 0
                width: heading.width - x
                height: heading.height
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
            visible: modelTasks.count > 0 && !card.settingsOpen
            color: card.divider
            Rectangle {
                color: card.accent
                radius: 1
                height: parent.height
                width: parent.width * modelTasks.completed / Math.max(1, modelTasks.count)
                Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            }
        }

        Preferences {
            host: card
            visible: card.settingsOpen
            Layout.fillWidth: true
        }

        RowLayout {
            visible: !!card.focusTask && !card.settingsOpen
            Layout.fillWidth: true
            Glyph { glyph: "timer"; size: 16; color: card.accent }
            Text {
                text: card.seconds > 0 ? Math.floor(card.seconds / 60) + ":" + ("0" + card.seconds % 60).slice(-2)
                                       : "Focus complete"
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: card.accent
            }
            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: card.collapsed && card.nextTask === card.focusTask ? "Focus" : card.focusTask?.title ?? ""
                color: card.muted
                font.pixelSize: 13
            }
            TextAction {
                objectName: "stopFocus"
                text: card.seconds > 0 ? "Stop" : "Dismiss"
                ink: card.accent
                onClicked: modelTasks.focus(-1, 0)
            }
        }

        Composer {
            id: composer
            Layout.fillWidth: true
            visible: !card.collapsed && !card.settingsOpen
            host: card
            onSubmit: card.submit()
            onDismiss: composer.entry.focus = false
        }

        ListView {
            id: list
            objectName: "list"
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, card.listHeight)
            visible: count > 0 && !card.collapsed && !card.settingsOpen
            enabled: card.ready
            clip: true
            cacheBuffer: card.dragIndex >= 0 ? Math.max(0, contentHeight) : 320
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
            visible: card.saveFailed || card.loadError !== "" || (!card.settingsOpen && undoTimer.running)
            Text {
                Layout.fillWidth: true
                text: card.loadError || (card.saveFailed ? "Changes not saved"
                      : undoTimer.last.toggle ? "Task completed"
                      : undoTimer.last.length > 1 ? undoTimer.last.length + " tasks removed" : "Task removed")
                color: card.saveFailed || card.loadError ? card.errorInk : card.muted
                font.pixelSize: 13
                wrapMode: Text.Wrap
            }
            TextAction {
                objectName: "action"
                ink: card.accent
                visible: !card.loadError
                text: card.saveFailed ? "Retry" : "Undo"
                onClicked: card.saveFailed ? card.retry() : card.undoRemoval()
            }
        }

        Loader {
            Layout.fillWidth: true
            active: modelTasks.completed > 0 && modelTasks.hideCompleted && !card.collapsed && !card.settingsOpen
            visible: active
            sourceComponent: CompletedBar { host: card }
        }
    }
}
