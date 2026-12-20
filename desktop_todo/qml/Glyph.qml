import QtQuick
import QtQuick.Shapes

// A small set of strokes in a 24-unit grid. No desktop icon theme required.
Item {
    id: icon

    required property string glyph
    required property color color
    property int size: 20
    property bool solid: false
    implicitWidth: size
    implicitHeight: size

    readonly property var paths: ({
        list: "M11 20 H6 Q3 20 3 17 V6 Q3 3 6 3 H16 Q19 3 19 6 V11 M8 8 H14 M8 12 H10 M14 18 L17 21 L22 15",
        plus: "M5 12 H19 M12 5 V19",
        cross: "M6 6 L18 18 M6 18 L18 6",
        check: "M4 12 L10 18 L20 6",
        grip: "M9 5 v.1 M15 5 v.1 M9 12 v.1 M15 12 v.1 M9 19 v.1 M15 19 v.1",
        edit: "M4 16 L16 4 Q18 2 20 4 Q22 6 20 8 L8 20 L3 21 Z M14 6 L18 10",
        star: "M12 2.8 L14.9 8.8 L21.5 9.7 L16.7 14.3 L17.9 21 L12 17.8 L6.1 21 L7.3 14.3 L2.5 9.7 L9.1 8.8 Z",
        up: "M6 15 L12 9 L18 15",
        down: "M6 9 L12 15 L18 9",
        more: "M5 12 h.1 M12 12 h.1 M19 12 h.1",
        sync: "M4 9 A8 8 0 0 1 18 6 L20 9 M20 4 V9 H15 M20 15 A8 8 0 0 1 6 18 L4 15 M4 20 V15 H9",
        alert: "M12 3 a9 9 0 1 0 0 18 a9 9 0 1 0 0 -18 M12 7 V13 M12 17 V17.2",
        settings: "M3 7 H6 M12 7 H21 M3 17 H12 M18 17 H21 M6 7 a3 3 0 1 0 6 0 a3 3 0 1 0 -6 0 M12 17 a3 3 0 1 0 6 0 a3 3 0 1 0 -6 0",
        timer: "M12 7 V12 L16 14 M12 3 a9 9 0 1 0 0 18 a9 9 0 1 0 0 -18",
        pin: "M8 4 H16 M9 4 V10 L5 14 V15 H19 V14 L15 10 V4 M12 15 V21"
    })

    Shape {
        width: 24
        height: 24
        anchors.centerIn: parent
        scale: icon.size / 24
        ShapePath {
            strokeColor: icon.color
            strokeWidth: icon.glyph === "grip" || icon.glyph === "more" ? 3.5 : 2.2
            fillColor: icon.solid ? icon.color : "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: icon.paths[icon.glyph] }
        }
    }
}
