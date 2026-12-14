/*
    Windows 11 sign-in screen for SDDM (Qt 6).
    Same look as the Windows 11 lock screen (lockscreen/LockScreen.qml).
    Pictures from the user's own Windows 11 ISO; fonts bundled because the sddm user
    cannot read ~/.local/share/fonts.
*/
import QtQuick
import org.kde.kirigami as Kirigami

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: "black"

    readonly property real s: Math.max(0.6, height / 1080)
    FontLoader { id: segoe; source: "fonts/segoeui.ttf" }
    FontLoader { id: segoeVar; source: "fonts/SegUIVar.ttf" }
    readonly property string uiFont: segoe.name
    readonly property string varFont: segoeVar.name

    property bool signIn: false
    property bool failed: false
    property bool busy: false
    property int userIndex: userModel.lastIndex >= 0 ? userModel.lastIndex : 0
    property int sessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0

    // name / picture of the selected user (from a hidden view over userModel)
    readonly property string userLogin: users.currentItem ? users.currentItem.login : userModel.lastUser
    readonly property string userReal: users.currentItem ? users.currentItem.real : userModel.lastUser
    readonly property string userIcon: users.currentItem ? users.currentItem.pic : ""

    function showSignIn() {
        if (root.signIn) return
        root.signIn = true
        passwordInput.forceActiveFocus()
        idle.restart()
    }
    function showCurtain() {
        root.signIn = false
        root.failed = false
        passwordInput.text = ""
        root.forceActiveFocus()
    }
    function login() {
        if (!passwordInput.text.length) return
        root.failed = false
        root.busy = true
        sddm.login(root.userLogin, passwordInput.text, root.sessionIndex)
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.busy = false
            root.failed = true
            passwordInput.text = ""
            okButton.forceActiveFocus()
        }
    }

    Timer {
        id: idle
        interval: 60000
        onTriggered: if (!passwordInput.text.length && !root.busy) root.showCurtain()
    }

    focus: true
    Component.onCompleted: root.forceActiveFocus()
    Keys.onPressed: (event) => {
        if (!root.signIn) {
            root.showSignIn()
            if (event.text.length === 1 && event.text.charCodeAt(0) >= 32) passwordInput.text = event.text
            event.accepted = true
        }
    }

    ListView {   // only used to read the roles of userModel
        id: users
        visible: false
        width: 1; height: 1
        model: userModel
        currentIndex: root.userIndex
        delegate: Item {
            required property string name
            required property string realName
            required property string icon
            readonly property string login: name
            readonly property string real: realName !== "" ? realName : name
            readonly property string pic: icon
        }
    }

    // ================================================================ background
    Image {
        anchors.fill: parent
        source: "images/lock.jpg"
        fillMode: Image.PreserveAspectCrop
    }
    Image {
        anchors.fill: parent
        source: "images/lock-blur.jpg"
        fillMode: Image.PreserveAspectCrop
        opacity: root.signIn ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
    }

    // ================================================================ curtain: clock + date
    Item {
        id: curtain
        width: parent.width; height: parent.height
        y: root.signIn ? -parent.height * 0.12 : 0
        opacity: root.signIn ? 0 : 1
        visible: opacity > 0
        Behavior on y { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 250 } }

        property date now: new Date()
        Timer { interval: 1000; running: true; repeat: true; onTriggered: curtain.now = new Date() }

        Text {
            id: clock
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(root.height * 0.098)
            text: Qt.formatTime(curtain.now, "HH:mm")
            color: "white"
            font { family: root.varFont; styleName: "Semibold Display"; pixelSize: Math.round(120 * root.s) }
        }
        Text {
            anchors { horizontalCenter: parent.horizontalCenter; top: clock.bottom; topMargin: -Math.round(8 * root.s) }
            text: Qt.locale().toString(curtain.now, "dddd, d MMMM")
            color: "white"
            font { family: root.varFont; styleName: "Semibold Text"; pixelSize: Math.round(22 * root.s) }
        }
        MouseArea { anchors.fill: parent; onClicked: root.showSignIn() }
    }

    // ================================================================ sign-in view
    Item {
        id: signInView
        anchors.fill: parent
        opacity: root.signIn ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
        MouseArea { anchors.fill: parent; onClicked: { powerMenu.visible = false; if (!root.failed) passwordInput.forceActiveFocus() } }

        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(root.height * 0.30)

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.round(192 * root.s); height: width
                Image {
                    id: avatarImg
                    visible: false
                    source: root.userIcon !== "" ? "file://" + root.userIcon : "images/user.png"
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
                text: root.userReal
                color: "white"
                font { family: root.varFont; styleName: "Semibold Display"; pixelSize: Math.round(28 * root.s) }
            }
            Item { width: 1; height: Math.round(24 * root.s) }

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.round(296 * root.s); height: Math.round(32 * root.s)
                visible: !root.failed
                Rectangle {
                    anchors.fill: parent
                    radius: 4 * root.s
                    color: passwordInput.activeFocus ? Qt.rgba(1, 1, 1, 0.95) : Qt.rgba(1, 1, 1, 0.72)
                    border.color: Qt.rgba(0, 0, 0, 0.1)
                    Rectangle {
                        visible: passwordInput.activeFocus
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 1; rightMargin: 1 }
                        height: 2 * root.s
                        radius: 1
                        color: "#005FB8"
                    }
                }
                TextInput {
                    id: passwordInput
                    anchors { left: parent.left; leftMargin: 11 * root.s; right: submitBtn.left; rightMargin: 4 * root.s; verticalCenter: parent.verticalCenter }
                    echoMode: eyeMa.pressed ? TextInput.Normal : TextInput.Password
                    passwordCharacter: "●"
                    font { family: root.uiFont; pixelSize: Math.round(14 * root.s) }
                    color: "#1B1B1B"
                    selectionColor: "#005FB8"
                    clip: true
                    enabled: !root.busy
                    onTextChanged: idle.restart()
                    onAccepted: root.login()
                    Keys.onEscapePressed: root.showCurtain()
                    Text {
                        visible: !passwordInput.text.length
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Password"
                        color: "#5D5D5D"
                        font: passwordInput.font
                    }
                }
                Kirigami.Icon {
                    visible: passwordInput.text.length > 0
                    anchors { right: submitBtn.left; rightMargin: 4 * root.s; verticalCenter: parent.verticalCenter }
                    width: 14 * root.s; height: width
                    source: Qt.resolvedUrl("images/eye.svg"); isMask: true; color: "#5D5D5D"
                    MouseArea { id: eyeMa; anchors.fill: parent; anchors.margins: -6 }
                }
                Rectangle {
                    id: submitBtn
                    anchors { right: parent.right; rightMargin: 3 * root.s; verticalCenter: parent.verticalCenter }
                    width: 26 * root.s; height: 26 * root.s
                    radius: 3 * root.s
                    color: subMa.pressed ? Qt.rgba(0, 0, 0, 0.08) : subMa.containsMouse ? Qt.rgba(0, 0, 0, 0.04) : "transparent"
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 14 * root.s; height: width
                        source: Qt.resolvedUrl("images/arrow-right.svg"); isMask: true; color: "#1B1B1B"
                    }
                    MouseArea { id: subMa; anchors.fill: parent; hoverEnabled: true; onClicked: root.login() }
                }
                Text {
                    visible: root.busy || (keyboard.capsLock && !root.busy)
                    anchors { top: parent.bottom; topMargin: 12 * root.s; horizontalCenter: parent.horizontalCenter }
                    text: root.busy ? "Welcome" : "Caps Lock is on"
                    color: "white"
                    font { family: root.uiFont; pixelSize: Math.round(14 * root.s) }
                }
            }

            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.failed
                spacing: Math.round(20 * root.s)
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "The password is incorrect. Try again."
                    color: "white"
                    font { family: root.uiFont; pixelSize: Math.round(14 * root.s) }
                }
                Rectangle {
                    id: okButton
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.round(120 * root.s); height: Math.round(32 * root.s)
                    radius: 4 * root.s
                    color: okMa.pressed ? Qt.rgba(1, 1, 1, 0.25) : (okMa.containsMouse || okButton.activeFocus) ? Qt.rgba(1, 1, 1, 0.35) : Qt.rgba(1, 1, 1, 0.2)
                    border.color: Qt.rgba(1, 1, 1, 0.3)
                    Text { anchors.centerIn: parent; text: "OK"; color: "white"
                           font { family: root.uiFont; pixelSize: Math.round(14 * root.s) } }
                    function dismiss() { root.failed = false; passwordInput.forceActiveFocus() }
                    Keys.onReturnPressed: dismiss()
                    Keys.onEnterPressed: dismiss()
                    Keys.onSpacePressed: dismiss()
                    Keys.onEscapePressed: dismiss()
                    MouseArea { id: okMa; anchors.fill: parent; hoverEnabled: true; onClicked: okButton.dismiss() }
                }
            }
        }

        // --- other users, bottom-left (only when there is more than one)
        Column {
            visible: userModel.count > 1
            anchors { left: parent.left; bottom: parent.bottom; leftMargin: 24 * root.s; bottomMargin: 24 * root.s }
            spacing: 4 * root.s
            Repeater {
                model: userModel
                delegate: Rectangle {
                    required property int index
                    required property string name
                    required property string realName
                    width: 220 * root.s; height: 48 * root.s; radius: 4 * root.s
                    color: index === root.userIndex ? Qt.rgba(1, 1, 1, 0.2) : uMa.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : "transparent"
                    Image { id: uPic; source: "images/user.png"; width: 32 * root.s; height: width; x: 8 * root.s
                            anchors.verticalCenter: parent.verticalCenter; sourceSize: Qt.size(64, 64) }
                    Text { anchors { left: uPic.right; leftMargin: 12 * root.s; verticalCenter: parent.verticalCenter }
                           text: realName !== "" ? realName : name; color: "white"
                           font { family: root.uiFont; pixelSize: Math.round(14 * root.s) } }
                    MouseArea { id: uMa; anchors.fill: parent; hoverEnabled: true
                                onClicked: { root.userIndex = index; root.failed = false; passwordInput.text = ""; passwordInput.forceActiveFocus() } }
                }
            }
        }

        // --- bottom-right: network / accessibility / power
        Row {
            anchors { right: parent.right; bottom: parent.bottom; rightMargin: 24 * root.s; bottomMargin: 24 * root.s }
            spacing: 8 * root.s
            Repeater {
                model: [ { icon: "wifi", act: "" }, { icon: "ease", act: "" }, { icon: "power", act: "power" } ]
                delegate: Rectangle {
                    required property var modelData
                    width: 40 * root.s; height: 40 * root.s; radius: 4 * root.s
                    color: bMa.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 20 * root.s; height: width
                        source: Qt.resolvedUrl("images/" + modelData.icon + ".svg"); isMask: true; color: "white"
                    }
                    MouseArea { id: bMa; anchors.fill: parent; hoverEnabled: true
                                onClicked: if (modelData.act === "power") powerMenu.visible = !powerMenu.visible }
                }
            }
        }
        Rectangle {
            id: powerMenu
            visible: false
            anchors { right: parent.right; bottom: parent.bottom; rightMargin: 24 * root.s; bottomMargin: 72 * root.s }
            width: 180 * root.s
            height: pmCol.implicitHeight + 8 * root.s
            radius: 8 * root.s
            color: "#F9F9F9"
            border.color: Qt.rgba(0, 0, 0, 0.12)
            Column {
                id: pmCol
                x: 4 * root.s; y: 4 * root.s; width: parent.width - 8 * root.s
                Repeater {
                    model: [
                        { label: "Sleep", icon: "sleep", ok: sddm.canSuspend, key: "sleep" },
                        { label: "Shut down", icon: "power", ok: sddm.canPowerOff, key: "off" },
                        { label: "Restart", icon: "restart", ok: sddm.canReboot, key: "reboot" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        visible: modelData.ok
                        width: pmCol.width; height: 34 * root.s; radius: 4 * root.s
                        color: pMa.containsMouse ? Qt.rgba(0, 0, 0, 0.05) : "transparent"
                        Kirigami.Icon { id: pIco; x: 12 * root.s; anchors.verticalCenter: parent.verticalCenter
                                        width: 14 * root.s; height: width
                                        source: Qt.resolvedUrl("images/" + modelData.icon + ".svg"); isMask: true; color: "#1B1B1B" }
                        Text { anchors { left: pIco.right; leftMargin: 14 * root.s; verticalCenter: parent.verticalCenter }
                               text: modelData.label; color: "#1B1B1B"
                               font { family: root.uiFont; pixelSize: Math.round(12 * root.s) } }
                        MouseArea { id: pMa; anchors.fill: parent; hoverEnabled: true
                                    onClicked: {
                                        powerMenu.visible = false
                                        if (modelData.key === "sleep") sddm.suspend()
                                        else if (modelData.key === "off") sddm.powerOff()
                                        else sddm.reboot()
                                    } }
                    }
                }
            }
        }
    }
}
