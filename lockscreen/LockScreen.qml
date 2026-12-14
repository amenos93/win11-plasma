/*
    Windows 11 lock screen for KDE Plasma 6 (kscreenlocker).
    Pictures from the user's own Windows 11 ISO (Windows/Web/Screen/img100.jpg, default user tile).
    Authentication flow mirrors Plasma's own LockScreenUi.qml (org.kde.plasma.desktop shell).
*/
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.sessions
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator

Item {
    id: root

    // ---- properties/signals kscreenlocker looks for
    property bool debug: false
    property string notification
    signal clearPassword()
    signal notificationRepeated()
    property bool viewVisible: false

    implicitWidth: 800
    implicitHeight: 600

    readonly property real s: Math.max(0.6, height / 1080)
    readonly property string uiFont: "Segoe UI"
    readonly property string userName: (typeof kscreenlocker_userName !== "undefined" && kscreenlocker_userName) ? kscreenlocker_userName : "User"
    readonly property string userImage: (typeof kscreenlocker_userImage !== "undefined" && kscreenlocker_userImage !== "")
        ? "file://" + kscreenlocker_userImage.split("/").map(encodeURIComponent).join("/") : "images/user.png"

    property bool signIn: false       // false: lock "curtain" with the clock; true: password view
    property string pendingPassword: ""
    property bool failed: false
    property bool busy: false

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

    // ---- authentication (same contract as Plasma's LockScreenUi)
    function submit() {
        const pw = passwordInput.text
        if (!pw.length) return
        root.failed = false
        root.busy = true
        if (authenticator.pamTimeout) {
            root.pendingPassword = pw
            passwordInput.enabled = false
        } else {
            authenticator.respond(pw)
        }
    }

    Connections {
        target: authenticator
        ignoreUnknownSignals: true
        function onFailed(kind) {
            if (kind != 0) return
            root.busy = false
            root.failed = true
            passwordInput.text = ""
            passwordInput.enabled = true
            okButton.forceActiveFocus()
            authenticator.startAuthenticating()
        }
        function onSucceeded() {
            authenticator.stopAuthenticating()
            Qt.quit()
        }
        function onPamTimeoutChanged() {
            if (!authenticator.pamTimeout && root.pendingPassword.length > 0) {
                authenticator.respond(root.pendingPassword)
                root.pendingPassword = ""
                passwordInput.enabled = true
            }
        }
        function onPromptForSecretChanged() {
            if (root.signIn) passwordInput.forceActiveFocus()
        }
    }
    Connections {
        target: root
        function onClearPassword() {
            passwordInput.text = ""
            root.showCurtain()
        }
    }

    SessionManagement { id: sessionManagement }
    Connections {
        target: sessionManagement
        function onAboutToSuspend() { root.clearPassword() }
    }
    KeyboardIndicator.KeyState { id: capsLockState; key: Qt.Key_CapsLock }

    Timer {   // keep the PAM conversation alive while locked
        interval: 1000
        running: !authenticator.unlocked
        repeat: true
        triggeredOnStart: true
        onTriggered: authenticator.startAuthenticating()
    }
    Timer {   // like Windows: back to the clock after a while without input
        id: idle
        interval: 30000
        onTriggered: if (!passwordInput.text.length && !root.busy) root.showCurtain()
    }

    focus: true
    Component.onCompleted: root.forceActiveFocus()
    Keys.onPressed: (event) => {
        if (!root.signIn) {
            root.showSignIn()
            // a typed character starts the password, like on Windows
            if (event.text.length === 1 && event.text.charCodeAt(0) >= 32) passwordInput.text = event.text
            event.accepted = true
        }
    }

    // ================================================================ background
    Image {
        id: wallpaper
        anchors.fill: parent
        source: "images/lock.jpg"
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
    }
    Image {   // blurred "acrylic" picture behind the sign-in view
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
            font { family: "Segoe UI Variable"; styleName: "Semibold Display"; pixelSize: Math.round(120 * root.s) }
        }
        Text {
            anchors { horizontalCenter: parent.horizontalCenter; top: clock.bottom; topMargin: -Math.round(8 * root.s) }
            text: Qt.locale().toString(curtain.now, "dddd, d MMMM")
            color: "white"
            font { family: "Segoe UI Variable"; styleName: "Semibold Text"; pixelSize: Math.round(22 * root.s) }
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
        MouseArea { anchors.fill: parent; onClicked: if (!root.failed) passwordInput.forceActiveFocus() }

        Column {
            id: block
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(root.height * 0.30)
            spacing: 0

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.round(192 * root.s); height: width
                Image {
                    id: avatarImg
                    visible: false
                    source: root.userImage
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
                text: root.userName
                color: "white"
                font { family: "Segoe UI Variable"; styleName: "Semibold Display"; pixelSize: Math.round(28 * root.s) }
            }
            Item { width: 1; height: Math.round(24 * root.s) }

            // --- password box (or the error message after a wrong password)
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.round(296 * root.s); height: Math.round(32 * root.s)
                visible: !root.failed

                Rectangle {
                    anchors.fill: parent
                    radius: 4 * root.s
                    color: passwordInput.activeFocus ? Qt.rgba(1, 1, 1, 0.95) : Qt.rgba(1, 1, 1, 0.72)
                    border.color: Qt.rgba(0, 0, 0, 0.1)
                    Rectangle {   // focused Windows 11 text box: accent bottom line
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
                    onTextChanged: idle.restart()
                    onAccepted: root.submit()
                    Keys.onEscapePressed: root.showCurtain()
                    Text {
                        visible: !passwordInput.text.length
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Password"
                        color: "#5D5D5D"
                        font: passwordInput.font
                    }
                }
                // "reveal password" eye, shown while typing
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
                    MouseArea { id: subMa; anchors.fill: parent; hoverEnabled: true; onClicked: root.submit() }
                }
                // busy dots under the box while PAM checks the password
                Text {
                    visible: root.busy
                    anchors { top: parent.bottom; topMargin: 12 * root.s; horizontalCenter: parent.horizontalCenter }
                    text: "Welcome"
                    color: "white"
                    font { family: root.uiFont; pixelSize: Math.round(14 * root.s) }
                }
                Text {
                    visible: capsLockState.locked && !root.busy
                    anchors { top: parent.bottom; topMargin: 12 * root.s; horizontalCenter: parent.horizontalCenter }
                    text: "Caps Lock is on"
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
                    color: okMa.pressed ? Qt.rgba(1, 1, 1, 0.25) : okMa.containsMouse || okButton.activeFocus ? Qt.rgba(1, 1, 1, 0.35) : Qt.rgba(1, 1, 1, 0.2)
                    border.color: Qt.rgba(1, 1, 1, 0.3)
                    Text { anchors.centerIn: parent; text: "OK"; color: "white"
                           font { family: root.uiFont; pixelSize: Math.round(14 * root.s) } }
                    Keys.onReturnPressed: okMa.clicked(null)
                    Keys.onEnterPressed: okMa.clicked(null)
                    Keys.onSpacePressed: okMa.clicked(null)
                    Keys.onEscapePressed: okMa.clicked(null)
                    MouseArea { id: okMa; anchors.fill: parent; hoverEnabled: true
                                onClicked: { root.failed = false; passwordInput.forceActiveFocus() } }
                }
            }
        }

        // --- bottom-right: network / accessibility / power, as on Windows 11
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

        // --- power flyout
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
                        { label: "Sleep", icon: "sleep", ok: sessionManagement.canSuspend, act: function() { sessionManagement.suspend() } },
                        { label: "Shut down", icon: "power", ok: sessionManagement.canShutdown, act: function() { sessionManagement.requestShutdown(0) } },
                        { label: "Restart", icon: "restart", ok: sessionManagement.canReboot, act: function() { sessionManagement.requestReboot(0) } }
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
                                    onClicked: { powerMenu.visible = false; modelData.act() } }
                    }
                }
            }
        }
    }
}
