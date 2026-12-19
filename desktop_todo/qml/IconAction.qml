import QtQuick
import QtQuick.Controls.Basic

Button {
    id: action
    required property string glyph
    required property string label
    property color ink: "#a5b4ba"
    property color highlight: "#f4f8f9"
    property color fill: "transparent"
    property int iconSize: 17
    property bool solid: false
    implicitWidth: 28
    implicitHeight: 28
    padding: 0
    font.pixelSize: 12
    focusPolicy: Qt.StrongFocus
    Accessible.name: label
    ToolTip.visible: hovered && !pressed
    ToolTip.text: label
    ToolTip.delay: 600
    background: Rectangle {
        radius: 7
        color: action.down ? "#36ffffff"
                           : action.hovered || action.visualFocus ? "#21ffffff" : action.fill
        border.color: action.visualFocus ? "#b4cad1" : "transparent"
    }
    contentItem: Glyph {
        glyph: action.glyph
        color: action.hovered || action.visualFocus ? action.highlight : action.ink
        size: action.iconSize
        solid: action.solid
    }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
}
