pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic

ColumnLayout {
    id: pane
    required property var host
    spacing: 6

    component Adjustment: RowLayout {
        id: adjust
        required property string caption
        required property string setting
        required property real low
        required property real high
        required property real step
        required property string unit
        Text {
            Layout.preferredWidth: 79
            text: adjust.caption
            color: pane.host.ink
            font.pixelSize: 13
        }
        Slider {
            id: slider
            objectName: adjust.setting
            Accessible.name: adjust.caption
            Layout.fillWidth: true
            Layout.minimumWidth: 50
            from: adjust.low
            to: adjust.high
            value: pane.host[adjust.setting]
            stepSize: adjust.step
            snapMode: Slider.SnapAlways
            onMoved: {
                pane.host[adjust.setting] = Math.round(value)
                if (!pressed) pane.host.edited()
            }
            onPressedChanged: if (!pressed) pane.host.edited()
            background: Rectangle {
                x: slider.leftPadding
                y: slider.height / 2 - 2
                height: 4
                width: slider.availableWidth
                radius: 2
                color: pane.host.divider
                Rectangle {
                    width: slider.visualPosition * parent.width
                    height: parent.height
                    radius: 2
                    color: pane.host.accent
                }
            }
            handle: Rectangle {
                implicitWidth: 16
                implicitHeight: 16
                x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
                y: (slider.height - height) / 2
                radius: 8
                color: pane.host.accent
                border.color: slider.visualFocus ? pane.host.ink : "transparent"
            }
        }
        Text {
            Layout.preferredWidth: 51
            horizontalAlignment: Text.AlignRight
            text: pane.host[adjust.setting] + adjust.unit
            color: pane.host.muted
            font.pixelSize: 12
        }
    }

    SyncSettings {
        Layout.fillWidth: true
        host: pane.host
        visible: pane.host.sync.page
    }
    ColumnLayout {
        visible: !pane.host.sync.page
        Layout.fillWidth: true
        spacing: 6
        Adjustment { caption: "Width"; setting: "cardWidth"; low: 312; high: 592; step: 8; unit: " px" }
        Adjustment { caption: "List limit"; setting: "listHeight"; low: 186; high: 486; step: 30; unit: " px" }
        Adjustment { caption: "Opacity"; setting: "alpha"; low: 55; high: 100; step: 1; unit: "%" }
        Adjustment { caption: "Focus"; setting: "minutes"; low: 5; high: 60; step: 5; unit: " min" }

        RowLayout {
            Layout.fillWidth: true
            TextAction {
                objectName: "theme"
                visible: pane.host.desktopLayer
                text: pane.host.followTheme ? "Noctalia · On" : "Noctalia · Off"
                ink: pane.host.accent
                onClicked: {
                    pane.host.followTheme = !pane.host.followTheme
                    pane.host.edited()
                }
            }
            Item { Layout.fillWidth: true }
            TextAction {
                text: "Reset"
                ink: pane.host.muted
                onClicked: {
                    pane.host.loadPreferences({})
                    pane.host.edited()
                }
            }
            TextAction {
                text: "Done"
                ink: pane.host.accent
                onClicked: pane.host.settingsOpen = false
            }
        }

        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: pane.host.divider }
        Button {
            id: link
            objectName: "syncSettings"
            Accessible.name: "Todoist sync"
            Layout.fillWidth: true
            implicitHeight: 35
            enabled: pane.host.ready
            onClicked: pane.host.sync.page = true
            background: Rectangle {
                color: link.hovered || link.visualFocus ? pane.host.field : "transparent"
                radius: 7
            }
            contentItem: RowLayout {
                spacing: 8
                Glyph { glyph: "sync"; size: 17; color: pane.host.accent }
                Text { text: "Todoist sync"; font.pixelSize: 13; color: pane.host.ink }
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    color: pane.host.sync.error ? pane.host.errorInk : pane.host.muted
                    text: pane.host.sync.error ? "Check sync" : pane.host.sync.status
                }
                Text { text: "›"; font.pixelSize: 19; color: pane.host.accent }
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
        }
    }
}
