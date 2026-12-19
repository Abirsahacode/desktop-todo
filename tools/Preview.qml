import QtQuick
import "../desktop_todo/qml"

Rectangle {
    width: 472
    height: 424
    gradient: Gradient {
        GradientStop { position: 0; color: "#405964" }
        GradientStop { position: 1; color: "#172e31" }
    }
    TodoCard {
        anchors.centerIn: parent
        Component.onCompleted: tasks.restore([
            {title: "Water the basil", done: true},
            {title: "Pick up the library books", done: true},
            {title: "Send the weekend photos", done: false, starred: true},
            {title: "Plan Sunday's bike ride", done: false}
        ])
    }
}
