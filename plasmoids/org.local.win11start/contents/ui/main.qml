// Windows 11 taskbar buttons (Start, Search, Task view) and Start menu for Plasma 6
import QtQuick
import QtQuick.Layouts
import QtCore
import QtQml
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.kicker as Kicker
import org.kde.plasma.plasma5support as P5Support
import org.kde.coreaddons as KCoreAddons

PlasmoidItem {
    id: root

    preferredRepresentation: compactRepresentation
    Plasmoid.icon: "start-here"

    // ---------------------------------------------------------------- Windows 11 look
    readonly property string uiFont: "Segoe UI"
    readonly property color textPrimary: "#1B1B1B"
    readonly property color textSecondary: "#5D5D5D"
    readonly property color accent: "#005FB8"
    readonly property color hoverFill: Qt.rgba(0, 0, 0, 0.037)
    readonly property color pressFill: Qt.rgba(0, 0, 0, 0.024)
    readonly property color cardFill: Qt.rgba(1, 1, 1, 0.70)
    readonly property color strokeColor: Qt.rgba(0, 0, 0, 0.0578)
    readonly property int menuW: 642
    readonly property int menuH: 726
    readonly property int shadowPad: 28          // transparent room around the menu for its shadow

    // icons exported from Segoe Fluent Icons (tools/glyphs2svg.py)
    readonly property string gSearch: "search"
    readonly property string gPower: "power"
    readonly property string gChevronR: "chevron-right"
    readonly property string gChevronL: "chevron-left"
    readonly property string gSleep: "sleep"
    readonly property string gRestart: "restart"
    readonly property string gLock: "lock"
    readonly property string gSignOut: "signout"
    readonly property string gSettings: "settings"
    readonly property string gPin: "pin"
    readonly property string gUnpin: "unpin"
    readonly property string gUp: "up"
    readonly property string gTaskView: "taskview"

    KCoreAddons.KUser { id: kuser }

    P5Support.DataSource {
        id: exe
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => disconnectSource(source)
    }
    function run(cmd) { exe.connectSource(cmd); root.menuOpen = false }

    Kicker.RootModel {
        id: rootModel
        autoPopulate: false
        appletInterface: root
        flat: true
        sorted: true
        showSeparators: false
        showAllApps: false
        showRecentApps: false
        showRecentDocs: false
        showPowerSession: false
        Component.onCompleted: {
            favoritesModel.initForClient("org.local.win11start.favorites.instance-" + Plasmoid.id)
            if (!Plasmoid.configuration.pinsInitialized) pinsInit.start()
            refresh()
        }
    }
    // First run: replace Kicker's system favourites with Windows-like default pins.
    // The favourites database loads asynchronously, so wait until it is there.
    Timer {
        id: pinsInit
        interval: 2500
        onTriggered: {
            const fav = rootModel.favoritesModel
            const old = []
            for (let i = 0; i < favIds.count; ++i) old.push(favIds.objectAt(i).fid)
            for (const id of old) fav.removeFavorite(id)
            for (const id of root.defaultPins) fav.addFavorite(id, -1)
            Plasmoid.configuration.pinsInitialized = true
        }
    }
    Instantiator {   // reads the favoriteId role of every pin (KAStatsFavoritesModel.favorites is empty)
        id: favIds
        model: rootModel.favoritesModel
        delegate: QtObject { required property var model; readonly property string fid: model.favoriteId || "" }
    }
    readonly property var defaultPins: [
                    "applications:firefox.desktop",
                    "applications:libreoffice-writer.desktop",
                    "applications:libreoffice-calc.desktop",
                    "applications:libreoffice-impress.desktop",
                    "applications:org.telegram.desktop.desktop",
                    "applications:systemsettings.desktop",
                    "applications:org.kde.gwenview.desktop",
                    "applications:org.kde.kcalc.desktop",
                    "applications:org.kde.spectacle.desktop",
                    "applications:org.kde.dolphin.desktop",
                    "applications:org.kde.konsole.desktop",
                    "applications:vlc.desktop",
                    "applications:org.kde.okular.desktop",
                    "applications:org.kde.ark.desktop"]
    readonly property var favorites: rootModel.favoritesModel

    // flat, alphabetical list of every application ("All apps")
    Kicker.AppsModel {
        id: allApps
        autoPopulate: true
        flat: true
        sorted: true
        showSeparators: false
        showTopLevelItems: true
        appletInterface: root
    }

    Kicker.RunnerModel {
        id: runnerModel
        appletInterface: root
        favoritesModel: rootModel.favoritesModel
        mergeResults: true
        runners: ["krunner_services", "krunner_systemsettings", "krunner_sessions", "krunner_powerdevil",
                  "calculator", "unitconverter", "locations", "krunner_recentdocuments", "baloosearch"]
    }

    Kicker.RecentUsageModel {
        id: recentDocs
        shownItems: Kicker.RecentUsageModel.OnlyDocs
        ordering: Kicker.RecentUsageModel.Recent
    }

    // ---------------------------------------------------------------- taskbar buttons
    component TaskbarButton: Item {
        id: tb
        property alias pressed: tbMa.pressed
        property alias hovered: tbMa.containsMouse
        property bool active: false
        signal clicked()
        implicitWidth: 40
        Layout.preferredWidth: 40
        Layout.fillHeight: true
        Rectangle {
            anchors.centerIn: parent
            width: 40; height: Math.min(40, tb.height - 4)
            radius: 4
            color: tb.active ? Qt.rgba(1, 1, 1, 0.7) : tbMa.containsMouse ? Qt.rgba(1, 1, 1, 0.7) : "transparent"
            border.color: (tb.active || tbMa.containsMouse) ? Qt.rgba(0, 0, 0, 0.06) : "transparent"
        }
        MouseArea {
            id: tbMa
            anchors.fill: parent
            hoverEnabled: true
            onClicked: tb.clicked()
        }
    }

    compactRepresentation: RowLayout {
        id: buttons
        spacing: 4
        Layout.minimumWidth: implicitWidth
        Layout.preferredWidth: implicitWidth
        Layout.maximumWidth: implicitWidth
        onHeightChanged: root.panelThickness = height
        Component.onCompleted: root.panelThickness = height
        Connections {
            target: Plasmoid
            function onActivated() { root.toggleMenu(false) }
        }

        TaskbarButton {
            id: startBtn
            active: root.menuOpen
            onClicked: root.toggleMenu(false)
            Image {
                anchors.centerIn: parent
                width: 24; height: 24
                sourceSize: Qt.size(48, 48)
                smooth: true; mipmap: true
                source: "../images/start.png"
                scale: startBtn.pressed ? 0.82 : 1
                Behavior on scale { NumberAnimation { duration: 90 } }
            }
        }
        TaskbarButton {
            id: searchBtn
            visible: Plasmoid.configuration.showSearch
            onClicked: root.toggleMenu(true)
            Glyph {
                anchors.centerIn: parent
                name: root.gSearch
                size: 18
                scale: searchBtn.pressed ? 0.85 : 1
            }
        }
        TaskbarButton {
            id: taskViewBtn
            visible: Plasmoid.configuration.showTaskView
            onClicked: exe.connectSource("qdbus6 org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component.invokeShortcut Overview")
            Item {
                anchors.centerIn: parent
                width: 22; height: 22
                scale: taskViewBtn.pressed ? 0.85 : 1
                // two overlapping windows, as in the Windows 11 Task view button
                Rectangle { x: 0; y: 3; width: 15; height: 15; radius: 3; color: "#2B2B2B" }
                Rectangle { x: 7; y: 5; width: 15; height: 15; radius: 3; color: "#7A7A7A"; border.color: "white"; border.width: 1 }
            }
        }
    }

    // ---------------------------------------------------------------- open / close
    property bool menuOpen: false
    property bool searchMode: false   // opened from the Search button
    property bool allAppsView: false
    property int panelThickness: 48
    property double menuClosedAt: 0
    function toggleMenu(fromSearch) {
        if (!root.menuOpen && Date.now() - root.menuClosedAt < 300) return
        root.searchMode = fromSearch
        root.menuOpen = !root.menuOpen
    }
    onMenuOpenChanged: {
        if (root.menuOpen) startMenu.openAtStart()
        else { startMenu.visible = false; root.allAppsView = false; popup.close() }
    }

    fullRepresentation: Item { Layout.preferredWidth: 1; Layout.preferredHeight: 1 }   // never shown
    activationTogglesExpanded: false
    onExpandedChanged: () => { if (root.expanded) Qt.callLater(() => { root.expanded = false }) }

    // ---------------------------------------------------------------- small widgets used in the menu
    component Glyph: Kirigami.Icon {
        property string name: ""
        property int size: 16
        width: size; height: size
        implicitWidth: size; implicitHeight: size
        source: Qt.resolvedUrl("../images/glyphs/" + name + ".svg")
        isMask: true
        color: root.textPrimary
    }
    component Label: Text {
        font.family: root.uiFont
        font.pixelSize: 12
        color: root.textPrimary
        elide: Text.ElideRight
        renderType: Text.QtRendering
    }
    component HoverCard: Rectangle {
        id: hc
        property alias hovered: hcMa.containsMouse
        property alias pressed: hcMa.pressed
        property bool highlighted: false
        signal clicked()
        signal rightClicked(real mx, real my)
        radius: 4
        color: hcMa.pressed ? root.pressFill : (hcMa.containsMouse || highlighted) ? Qt.rgba(1, 1, 1, 0.6) : "transparent"
        border.color: (hcMa.containsMouse || highlighted) ? Qt.rgba(0, 0, 0, 0.04) : "transparent"
        MouseArea {
            id: hcMa
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: (mouse) => {
                if (mouse.button === Qt.RightButton) {
                    const p = hc.mapToItem(menuBody, mouse.x, mouse.y)
                    hc.rightClicked(p.x, p.y)
                } else hc.clicked()
            }
        }
    }
    component PillButton: Rectangle {
        id: pb
        property string label: ""
        property bool chevronLeft: false
        signal clicked()
        height: 24
        width: pbRow.implicitWidth + 20
        radius: 4
        color: pbMa.pressed ? Qt.rgba(1, 1, 1, 0.5) : pbMa.containsMouse ? Qt.rgba(1, 1, 1, 0.95) : Qt.rgba(1, 1, 1, 0.7)
        border.color: Qt.rgba(0, 0, 0, 0.0578)
        Rectangle {   // the darker bottom edge of Windows 11 buttons
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 3; rightMargin: 3 }
            height: 1; color: Qt.rgba(0, 0, 0, 0.09)
        }
        Row {
            id: pbRow
            anchors.centerIn: parent
            spacing: 8
            layoutDirection: pb.chevronLeft ? Qt.RightToLeft : Qt.LeftToRight
            Label { text: pb.label; anchors.verticalCenter: parent.verticalCenter }
            Glyph { name: pb.chevronLeft ? root.gChevronL : root.gChevronR; size: 10; anchors.verticalCenter: parent.verticalCenter }
        }
        MouseArea { id: pbMa; anchors.fill: parent; hoverEnabled: true; onClicked: pb.clicked() }
    }

    // ---------------------------------------------------------------- the Start menu window
    PlasmaCore.Dialog {
        id: startMenu
        visible: false
        location: PlasmaCore.Types.Floating
        backgroundHints: PlasmaCore.Dialog.NoBackground
        hideOnWindowDeactivate: true
        flags: Qt.WindowStaysOnTopHint
        onVisibleChanged: {
            if (!visible && root.menuOpen) {
                root.menuClosedAt = Date.now()
                root.menuOpen = false
            }
        }
        function openAtStart() {
            const g = root.screenGeometry
            if (g && g.width > 0) {
                x = g.x + Math.round((g.width - mainItem.width) / 2)
                const a = root.availableScreenRect
                const bottom = (a && a.height > 0) ? g.y + a.y + a.height : g.y + g.height - 48
                y = bottom - 12 - root.menuH - root.shadowPad
            }
            search.text = ""
            visible = true
            requestActivate()
            mainItem.forceActiveFocus()
            search.forceActiveFocus()
            openAnim.restart()
        }

        mainItem: Item {
            id: frame
            width: root.menuW + 2 * root.shadowPad
            height: root.menuH + 2 * root.shadowPad
            Layout.minimumWidth: width
            Layout.maximumWidth: width
            Layout.minimumHeight: height
            Layout.maximumHeight: height
            Keys.onEscapePressed: root.menuOpen = false

            // clicks on the transparent shadow area close the menu
            MouseArea { anchors.fill: parent; onClicked: root.menuOpen = false }

            // Windows 11 slides the menu up from the taskbar
            NumberAnimation { id: openAnim; target: menuBody; property: "y"; from: root.shadowPad + 60; to: root.shadowPad
                              duration: 250; easing.type: Easing.OutCubic }

            Kirigami.ShadowedRectangle {
                id: menuBody
                x: root.shadowPad; y: root.shadowPad
                width: root.menuW; height: root.menuH
                radius: 8
                color: "#F2F3F5"
                border.color: Qt.rgba(0, 0, 0, 0.10)
                border.width: 1
                shadow.size: 30
                shadow.yOffset: 8
                shadow.color: Qt.rgba(0, 0, 0, 0.26)
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: popup.close() }   // swallow clicks

                // ------------------------------------------------ search box
                Rectangle {
                    id: searchBox
                    x: 32; y: 32
                    width: parent.width - 64; height: 36
                    radius: 18
                    color: search.activeFocus ? "white" : Qt.rgba(1, 1, 1, 0.8)
                    border.color: Qt.rgba(0, 0, 0, 0.0578)
                    Rectangle {   // accent underline of a focused Windows 11 text box
                        visible: search.activeFocus
                        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                        width: parent.width - 2 * parent.radius; height: 2; radius: 1
                        color: root.accent
                    }
                    Glyph { id: sGlyph; name: root.gSearch; size: 14; color: root.textSecondary
                            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter } }
                    TextInput {
                        id: search
                        anchors { left: sGlyph.right; leftMargin: 12; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        font { family: root.uiFont; pixelSize: 14 }
                        color: root.textPrimary
                        selectionColor: root.accent
                        clip: true
                        selectByMouse: true
                        onTextChanged: { results.currentIndex = 0; runnerModel.query = text }
                        onAccepted: if (results.model && results.count > 0) { results.model.trigger(Math.max(0, results.currentIndex), "", null); root.menuOpen = false }
                        Keys.onDownPressed: if (results.count) results.currentIndex = Math.min(results.count - 1, results.currentIndex + 1)
                        Keys.onUpPressed: if (results.count) results.currentIndex = Math.max(0, results.currentIndex - 1)
                        Keys.onEscapePressed: (event) => { if (text.length) { text = ""; event.accepted = true } else root.menuOpen = false }
                        Label {
                            visible: !search.text.length
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Search for apps, settings, and documents"
                            color: root.textSecondary
                            font.pixelSize: 14
                        }
                    }
                }

                // ------------------------------------------------ home: Pinned + Recommended
                Item {
                    id: home
                    x: 0; y: 80; width: parent.width; height: parent.height - 80 - 64
                    visible: !root.allAppsView && search.text.length === 0
                    opacity: visible ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 120 } }

                    Label { x: 52; y: 22; text: "Pinned"; font.pixelSize: 14; font.weight: Font.DemiBold }
                    PillButton { x: parent.width - 52 - width; y: 18; label: "All"; onClicked: root.allAppsView = true }

                    GridView {
                        id: pinned
                        x: 32; y: 56
                        width: 6 * 96; height: 3 * 84
                        cellWidth: 96; cellHeight: 84
                        clip: true
                        model: root.favorites
                        snapMode: GridView.SnapOneRow
                        boundsBehavior: Flickable.StopAtBounds
                        delegate: HoverCard {
                            width: 92; height: 80
                            onClicked: { root.favorites.trigger(index, "", null); root.menuOpen = false }
                            onRightClicked: (mx, my) => popup.openFor(mx, my, [
                                { label: "Unpin from Start", glyph: root.gUnpin, act: () => root.favorites.removeFavorite(model.favoriteId) },
                                { label: "Move to front", glyph: root.gUp, act: () => root.favorites.moveRow(index, 0) }
                            ])
                            Kirigami.Icon { source: model.decoration; width: 32; height: 32
                                            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 12 } }
                            Label {
                                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 52; leftMargin: 4; rightMargin: 4 }
                                horizontalAlignment: Text.AlignHCenter
                                text: model.display
                                maximumLineCount: 2
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                    // page dots, as in Windows 11, when there are more than 18 pins
                    Column {
                        visible: pinned.contentHeight > pinned.height + 1
                        anchors { left: pinned.right; leftMargin: 6; verticalCenter: pinned.verticalCenter }
                        spacing: 6
                        Repeater {
                            model: Math.ceil(pinned.contentHeight / pinned.height)
                            Rectangle {
                                width: 4; height: 4; radius: 2
                                color: Math.round(pinned.contentY / pinned.height) === index ? root.textPrimary : "#A0A0A0"
                                MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: pinned.contentY = index * pinned.height }
                            }
                        }
                    }

                    Label { x: 52; y: pinned.y + pinned.height + 24; text: "Recommended"; font.pixelSize: 14; font.weight: Font.DemiBold }
                    GridView {
                        id: recommended
                        x: 32; y: pinned.y + pinned.height + 58
                        width: parent.width - 64; height: 3 * 56
                        cellWidth: width / 2; cellHeight: 56
                        interactive: false
                        clip: true
                        model: recentDocs
                        delegate: HoverCard {
                            width: recommended.cellWidth - 4; height: 52
                            onClicked: { recentDocs.trigger(index, "", null); root.menuOpen = false }
                            Kirigami.Icon { id: ri; source: model.decoration; width: 32; height: 32
                                            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter } }
                            Column {
                                anchors { left: ri.right; leftMargin: 16; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                Label { width: parent.width; text: model.display }
                                Label {
                                    width: parent.width; color: root.textSecondary
                                    text: {
                                        const u = (model.url || "").toString()
                                        if (!u.length) return model.description || ""
                                        const p = decodeURIComponent(u.replace(/^file:\/\//, "")).split("/")
                                        p.pop()
                                        return p.length ? p[p.length - 1] : ""
                                    }
                                }
                            }
                        }
                    }
                    Column {
                        visible: recentDocs.count === 0
                        anchors { horizontalCenter: parent.horizontalCenter; top: recommended.top; topMargin: 40 }
                        spacing: 4
                        Label { anchors.horizontalCenter: parent.horizontalCenter; color: root.textSecondary
                                text: "The more you use your device, the more we'll show your new apps and recent files here." }
                    }
                }

                // ------------------------------------------------ All apps
                Item {
                    id: allView
                    x: 0; y: 80; width: parent.width; height: parent.height - 80 - 64
                    visible: root.allAppsView && search.text.length === 0
                    Label { x: 52; y: 22; text: "All"; font.pixelSize: 14; font.weight: Font.DemiBold }
                    PillButton { x: parent.width - 52 - width; y: 18; label: "Back"; chevronLeft: true; onClicked: root.allAppsView = false }
                    ListView {
                        id: appList
                        x: 32; y: 56; width: parent.width - 64; height: parent.height - 56 - 8
                        clip: true
                        model: allApps
                        boundsBehavior: Flickable.StopAtBounds
                        section.property: "display"
                        section.criteria: ViewSection.FirstCharacter
                        section.delegate: Item {
                            width: appList.width; height: 36
                            Label { x: 20; anchors.verticalCenter: parent.verticalCenter
                                    text: /[A-Za-z]/.test(section) ? section.toUpperCase() : "#"; font.weight: Font.DemiBold }
                        }
                        delegate: HoverCard {
                            width: appList.width - 12; height: 36
                            onClicked: { allApps.trigger(index, "", null); root.menuOpen = false }
                            onRightClicked: (mx, my) => popup.openFor(mx, my, [
                                root.favorites.isFavorite(model.favoriteId)
                                    ? { label: "Unpin from Start", glyph: root.gUnpin, act: () => root.favorites.removeFavorite(model.favoriteId) }
                                    : { label: "Pin to Start", glyph: root.gPin, act: () => root.favorites.addFavorite(model.favoriteId, -1) }
                            ])
                            Kirigami.Icon { id: ai; source: model.decoration; width: 24; height: 24
                                            anchors { left: parent.left; leftMargin: 20; verticalCenter: parent.verticalCenter } }
                            Label { anchors { left: ai.right; leftMargin: 16; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                    text: model.display }
                        }
                    }
                }

                // ------------------------------------------------ search results
                Item {
                    id: searchView
                    x: 0; y: 80; width: parent.width; height: parent.height - 80 - 64
                    visible: search.text.length > 0
                    Label { x: 52; y: 22; text: results.count ? "Best match" : (runnerModel.querying ? "Searching…" : "No results")
                            font.pixelSize: 14; font.weight: Font.DemiBold }
                    ListView {
                        id: results
                        x: 32; y: 56; width: parent.width - 64; height: parent.height - 56 - 8
                        clip: true
                        currentIndex: 0
                        model: runnerModel.count > 0 ? runnerModel.modelForRow(0) : null
                        delegate: HoverCard {
                            width: results.width; height: index === 0 ? 64 : 40
                            highlighted: ListView.isCurrentItem
                            onClicked: { results.model.trigger(index, "", null); root.menuOpen = false }
                            Rectangle { visible: parent.highlighted; width: 3; height: 16; radius: 1.5; color: root.accent
                                        anchors { left: parent.left; verticalCenter: parent.verticalCenter } }
                            Kirigami.Icon { id: sri; source: model.decoration; width: index === 0 ? 32 : 24; height: width
                                            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter } }
                            Column {
                                anchors { left: sri.right; leftMargin: 16; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                Label { width: parent.width; text: model.display; font.pixelSize: index === 0 ? 14 : 12 }
                                Label { width: parent.width; text: model.description || ""; visible: text.length > 0; color: root.textSecondary }
                            }
                        }
                    }
                }

                // ------------------------------------------------ bottom bar: user + power
                Rectangle {
                    id: bottomBar
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 1 }
                    height: 63
                    color: Qt.rgba(0, 0, 0, 0.025)
                    radius: 7
                    Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 8; color: parent.color }  // square top
                    Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: Qt.rgba(0, 0, 0, 0.08) }

                    HoverCard {
                        id: userBtn
                        x: 51; anchors.verticalCenter: parent.verticalCenter
                        width: userRow.implicitWidth + 24; height: 40
                        onClicked: popup.openFor(x, bottomBar.y + y - 4, [
                            { label: "Change account settings", glyph: root.gSettings, act: () => root.run("systemsettings kcm_users") },
                            { label: "Lock", glyph: root.gLock, act: () => root.run("loginctl lock-session") },
                            { label: "Sign out", glyph: root.gSignOut, act: () => root.run("qdbus6 org.kde.Shutdown /Shutdown org.kde.Shutdown.logout") }
                        ], true)
                        Row {
                            id: userRow
                            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                            spacing: 12
                            Item {
                                width: 32; height: 32
                                Image {
                                    id: avatarImg
                                    visible: false
                                    source: kuser.faceIconUrl.toString().length ? kuser.faceIconUrl : "../images/user.png"
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize: Qt.size(64, 64)
                                    smooth: true
                                }
                                Kirigami.ShadowedTexture {
                                    anchors.fill: parent
                                    radius: 16
                                    color: "transparent"
                                    source: avatarImg
                                }
                            }
                            Label { anchors.verticalCenter: parent.verticalCenter; text: kuser.fullName || kuser.loginName }
                        }
                    }

                    HoverCard {
                        id: powerBtn
                        anchors { right: parent.right; rightMargin: 51; verticalCenter: parent.verticalCenter }
                        width: 40; height: 40
                        onClicked: popup.openFor(bottomBar.x + x + width, bottomBar.y + y - 4, [
                            { label: "Sleep", glyph: root.gSleep, act: () => root.run("systemctl suspend") },
                            { label: "Shut down", glyph: root.gPower, act: () => root.run("qdbus6 org.kde.Shutdown /Shutdown org.kde.Shutdown.logoutAndShutdown") },
                            { label: "Restart", glyph: root.gRestart, act: () => root.run("qdbus6 org.kde.Shutdown /Shutdown org.kde.Shutdown.logoutAndReboot") }
                        ], true, true)
                        Glyph { anchors.centerIn: parent; name: root.gPower; size: 16 }
                    }
                }

                // ------------------------------------------------ flyout menu (power, user, right-click)
                Item {
                    id: popup
                    anchors.fill: parent
                    visible: false
                    z: 100
                    property var items: []
                    property real px: 0
                    property real py: 0
                    property bool above: false
                    property bool alignRight: false
                    function openFor(x, y, list, above, alignRight) {
                        items = list; px = x; py = y; popup.above = !!above; popup.alignRight = !!alignRight
                        visible = true
                    }
                    function close() { visible = false }
                    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: popup.close() }
                    Kirigami.ShadowedRectangle {
                        id: flyout
                        width: 220
                        height: flyCol.implicitHeight + 8
                        x: Math.max(4, Math.min(menuBody.width - width - 4, popup.alignRight ? popup.px - width : popup.px))
                        y: popup.above ? popup.py - height : Math.min(menuBody.height - height - 4, popup.py)
                        radius: 8
                        color: "#F9F9F9"
                        border.color: Qt.rgba(0, 0, 0, 0.12)
                        border.width: 1
                        shadow.size: 16
                        shadow.yOffset: 4
                        shadow.color: Qt.rgba(0, 0, 0, 0.22)
                        Column {
                            id: flyCol
                            x: 4; y: 4; width: parent.width - 8
                            Repeater {
                                model: popup.items
                                delegate: HoverCard {
                                    width: flyCol.width; height: 34
                                    onClicked: { const a = modelData.act; popup.close(); a() }
                                    Glyph { id: fg; name: modelData.glyph; size: 14
                                            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter } }
                                    Label { text: modelData.label; anchors { left: fg.right; leftMargin: 14; verticalCenter: parent.verticalCenter } }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
