import QtQuick
import QtQuick.Controls.Basic

Button {
    id: action
    property color ink: "#b4cad1"
    implicitHeight: 26
    horizontalPadding: 6
    verticalPadding: 3
    background: Rectangle {
        radius: 6
        color: action.hovered || action.visualFocus ? "#25ffffff" : "transparent"
    }
    contentItem: Text {
        text: action.text
        color: action.ink
        font.pixelSize: 13
        font.weight: Font.Medium
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
}
