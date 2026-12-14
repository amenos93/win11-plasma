// Windows 11: a narrow strip at the right end of the taskbar; click = show desktop
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: "NoBackground"
    P5Support.DataSource { id: exe; engine: "executable"; connectedSources: []
                           onNewData: (s, d) => disconnectSource(s) }
    fullRepresentation: Item {
        Layout.minimumWidth: 12
        Layout.preferredWidth: 12
        Layout.maximumWidth: 12
        Layout.fillHeight: true
        Rectangle {
            anchors { right: parent.right; rightMargin: 0; verticalCenter: parent.verticalCenter }
            width: 1; height: 16
            color: Qt.rgba(0, 0, 0, ma.containsMouse ? 0.35 : 0.18)
        }
        MouseArea {
            id: ma
            anchors { fill: parent; rightMargin: -8 }   // reach the screen edge
            hoverEnabled: true
            onClicked: exe.connectSource("qdbus6 org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component.invokeShortcut 'Show Desktop'")
        }
    }
}
