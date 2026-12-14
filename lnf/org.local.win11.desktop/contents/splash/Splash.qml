// Windows 11 sign-in "Welcome" screen shown by KSplash while Plasma starts
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.coreaddons as KCoreAddons

Rectangle {
    id: root
    color: "black"
    property int stage
    readonly property real s: Math.max(0.6, height / 1080)

    KCoreAddons.KUser { id: kuser }

    Image {
        anchors.fill: parent
        source: "images/lock-blur.jpg"
        fillMode: Image.PreserveAspectCrop
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(root.height * 0.30)
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(192 * root.s); height: width
            Image {
                id: avatarImg
                visible: false
                source: kuser.faceIconUrl.toString().length ? kuser.faceIconUrl : "images/user.png"
                sourceSize: Qt.size(256, 256)
                fillMode: Image.PreserveAspectCrop
                onStatusChanged: if (status === Image.Error) source = "images/user.png"
            }
            Kirigami.ShadowedTexture {
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                source: avatarImg
            }
        }
        Item { width: 1; height: Math.round(16 * root.s) }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: kuser.fullName || kuser.loginName
            color: "white"
            font { family: "Segoe UI Variable"; styleName: "Semibold Display"; pixelSize: Math.round(28 * root.s) }
        }
        Item { width: 1; height: Math.round(28 * root.s) }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Math.round(14 * root.s)
            Image {
                id: ring
                property int frame: 0
                width: Math.round(30 * root.s); height: width
                anchors.verticalCenter: parent.verticalCenter
                source: "images/ring-" + frame + ".png"
                smooth: true
                Timer { interval: 20; running: true; repeat: true; onTriggered: ring.frame = (ring.frame + 1) % 119 }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Welcome"
                color: "white"
                font { family: "Segoe UI"; pixelSize: Math.round(20 * root.s) }
            }
        }
    }
}
