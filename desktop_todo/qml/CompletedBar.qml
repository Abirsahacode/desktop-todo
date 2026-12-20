import QtQuick
import QtQuick.Layouts

RowLayout {
    id: bar
    required property var host
    spacing: 0
    TextAction {
        objectName: "filter"
        text: (bar.host.tasks.hideCompleted ? "▸  " : "▾  ") + "Completed (" + bar.host.tasks.completed + ")"
        ink: bar.host.muted
        onClicked: {
            if (!bar.host.finishEdit()) return
            bar.host.menuKey = -1
            bar.host.tasks.hideCompleted = !bar.host.tasks.hideCompleted
            bar.host.edited()
        }
    }
    Item { Layout.fillWidth: true }
    TextAction {
        objectName: "clearDone"
        visible: !bar.host.tasks.hideCompleted && bar.host.tasks.clearable > 0
        text: "Clear done"
        ink: hovered ? bar.host.errorInk : bar.host.muted
        onClicked: bar.host.removeTask(null)
    }
}
