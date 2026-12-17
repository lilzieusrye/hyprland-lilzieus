// ~/.config/quickshell/SettingsWindow.qml
// Clean, real native FloatingWindow (supports SUPER+drag, cross-monitor drag,
// native titlebar drag, SUPER+right-click resize, and SUPER+Q / Esc close).
// Grouped sidebar with redundant Arch/bloat pages removed.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "SettingsPages"

Scope {
    id: root

    property bool showing: false
    property int selectedIndex: 0
    property string searchQuery: ""

    // Streamlined, grouped pages (dropped broken Arch UpdatesPage & slow StoragePage)
    readonly property var navItems: [
        // INTERFACE
        { group: "INTERFACE", key: "appearance", name: "Appearance", icon: "󰏘", page: "AppearancePage" },
        { group: "INTERFACE", key: "themes",     name: "Themes",     icon: "󰉼", page: "ThemesPage" },
        { group: "INTERFACE", key: "bar",        name: "Bar",        icon: "\ue690", page: "BarPage" },
        { group: "INTERFACE", key: "dock",       name: "Dock & Wave",icon: "󰘔", page: "DockPage" },
        { group: "INTERFACE", key: "sidepanel",  name: "Side Panel", icon: "\uec02", page: "SidePanelPage" },
        // DEVICES
        { group: "DEVICES",   key: "display",    name: "Display",    icon: "󰍹", page: "DisplayPage" },
        { group: "DEVICES",   key: "sound",      name: "Audio",      icon: "󰕾", page: "AudioPage" },
        { group: "DEVICES",   key: "input",      name: "Input",      icon: "\udb83\udfb0", page: "InputPage" },
        { group: "DEVICES",   key: "network",    name: "Network",    icon: "󰖩", page: "NetworkPage" },
        { group: "DEVICES",   key: "bluetooth",  name: "Bluetooth",  icon: "\uf294", page: "BluetoothPage" },
        // SYSTEM
        { group: "SYSTEM",    key: "keybinds",   name: "Keybinds",   icon: "\ue612", page: "KeybindsPage" },
        { group: "SYSTEM",    key: "system",     name: "System",     icon: "󰒓", page: "SystemPage" }
    ]

    readonly property var filteredNavItems: {
        const q = root.searchQuery.trim().toLowerCase()
        const out = []
        let lastGroup = ""
        for (let i = 0; i < root.navItems.length; i++) {
            const item = root.navItems[i]
            if (q !== "" && item.name.toLowerCase().indexOf(q) < 0 && item.group.toLowerCase().indexOf(q) < 0)
                continue
            const showGroup = (q === "" && item.group !== lastGroup)
            if (showGroup) lastGroup = item.group
            out.push({
                group: item.group,
                showGroup: showGroup,
                key: item.key,
                name: item.name,
                icon: item.icon,
                page: item.page,
                origIndex: i
            })
        }
        return out
    }

    function openByKey(key) {
        for (let i = 0; i < root.navItems.length; i++) {
            if (root.navItems[i].key === key) {
                root.selectedIndex = i
                break
            }
        }
        root.show()
    }

    function show() {
        root.showing = true
    }

    function hide() {
        root.showing = false
        root.searchQuery = ""
    }

    function toggle() {
        if (root.showing) root.hide()
        else root.show()
    }

    function stepPage(delta) {
        const n = root.navItems.length
        if (n <= 0) return
        root.selectedIndex = (root.selectedIndex + delta + n) % n
    }

    // Preserve all existing Bar/SidePanel/Keybind IPC targets (and fix swapped appearance/bar!)
    IpcHandler {
        target: "settings"
        function toggle(): void     { root.toggle() }
        function show(): void       { root.show() }
        function hide(): void       { root.hide() }
        function system(): void     { root.openByKey("system") }
        function sound(): void      { root.openByKey("sound") }
        function appearance(): void { root.openByKey("appearance") }
        function themes(): void     { root.openByKey("themes") }
        function bar(): void        { root.openByKey("bar") }
        function dock(): void       { root.openByKey("dock") }
        function sidepanel(): void  { root.openByKey("sidepanel") }
        function display(): void    { root.openByKey("display") }
        function input(): void      { root.openByKey("input") }
        function network(): void    { root.openByKey("network") }
        function bluetooth(): void  { root.openByKey("bluetooth") }
        function keybinds(): void   { root.openByKey("keybinds") }
    }

    // Real Wayland XDG toplevel window — Hyprland handles SUPER+drag, cross-monitor move,
    // SUPER+right-click resize, SUPER+Q close, and workspace moves natively!
    FloatingWindow {
        id: win

        title: "Hyprland Settings"
        visible: root.showing
        color: Theme.alpha(Theme._bgBase, Math.min(Math.max(0.95, Theme.bgAlpha), 254 / 255))

        implicitWidth: 1080
        implicitHeight: 720
        minimumSize.width: 780
        minimumSize.height: 500

        onClosed: {
            root.showing = false
            root.searchQuery = ""
        }

        onVisibleChanged: {
            if (visible) keyRoot.forceActiveFocus()
        }

        Shortcut {
            sequence: "Ctrl+F"
            context: Qt.WindowShortcut
            enabled: win.visible
            onActivated: {
                searchInput.forceActiveFocus()
                searchInput.selectAll()
            }
        }

        Item {
            id: keyRoot
            anchors.fill: parent
            focus: true

            Keys.onEscapePressed: {
                if (root.searchQuery !== "") {
                    root.searchQuery = ""
                } else {
                    root.hide()
                }
            }
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                    root.stepPage(-1)
                    event.accepted = true
                } else if (event.key === Qt.Key_Tab) {
                    root.stepPage(1)
                    event.accepted = true
                }
            }

            // Optional user background image if enabled in Theme
            BackgroundImage {
                id: bgPic
                anchors.fill: parent
                radius: 0
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // ---- Top Header Bar (native drag via startSystemMove + search + close) ----
                Rectangle {
                    id: headerBar
                    Layout.fillWidth: true
                    Layout.preferredHeight: 46
                    color: Theme.alpha(Theme.bgPanel, 0.92)

                    // Native drag handle across empty header space
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        onPressed: win.startSystemMove()
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 12
                        spacing: 12

                        // Left breadcrumb: SETTINGS / <ACTIVE PAGE>
                        Row {
                            spacing: 8
                            Layout.alignment: Qt.AlignVCenter

                            Rectangle {
                                width: 7
                                height: 7
                                radius: 4
                                anchors.verticalCenter: parent.verticalCenter
                                color: Theme.accentSolid
                            }

                            Text {
                                text: "SETTINGS"
                                color: Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                text: "/"
                                color: Theme.textFaint
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                text: root.navItems[root.selectedIndex]
                                    ? root.navItems[root.selectedIndex].name.toUpperCase()
                                    : ""
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        Item { Layout.fillWidth: true }

                        // Compact Search Input
                        Rectangle {
                            Layout.preferredWidth: 210
                            Layout.preferredHeight: 28
                            radius: 8
                            color: Theme.alpha(Theme._bgBase, 0.7)
                            border.width: 1
                            border.color: searchInput.activeFocus ? Theme.accentSolid : Theme.border

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 9
                                anchors.rightMargin: 8
                                spacing: 6

                                Text {
                                    text: "󰍉"
                                    font.family: Theme.iconFont
                                    font.pixelSize: 12
                                    color: searchInput.activeFocus ? Theme.accentSolid : Theme.textFaint
                                }

                                TextInput {
                                    id: searchInput
                                    Layout.fillWidth: true
                                    clip: true
                                    color: Theme.text
                                    selectionColor: Theme.alpha(Theme.accentSolid, 0.35)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    selectByMouse: true
                                    onTextChanged: root.searchQuery = text
                                    onAccepted: {
                                        if (root.filteredNavItems.length > 0) {
                                            root.selectedIndex = root.filteredNavItems[0].origIndex
                                            keyRoot.forceActiveFocus()
                                        }
                                    }
                                    Keys.onEscapePressed: {
                                        if (text !== "") root.searchQuery = ""
                                        else root.hide()
                                    }
                                    Connections {
                                        target: root
                                        function onSearchQueryChanged() {
                                            if (searchInput.text !== root.searchQuery)
                                                searchInput.text = root.searchQuery
                                        }
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Filter  (Ctrl+F)"
                                        font: parent.font
                                        color: Theme.textFaint
                                        visible: parent.text === "" && !parent.activeFocus
                                    }
                                }

                                Text {
                                    visible: root.searchQuery !== ""
                                    text: "×"
                                    color: Theme.textDim
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.searchQuery = ""
                                    }
                                }
                            }
                        }

                        // Crisp Close Button
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 8
                            color: closeMa.containsMouse ? Theme.alpha(Theme.danger, 0.22) : "transparent"
                            border.width: 1
                            border.color: closeMa.containsMouse ? Theme.alpha(Theme.danger, 0.55) : "transparent"
                            Behavior on color { ColorAnimation { duration: 110 } }

                            Text {
                                anchors.centerIn: parent
                                text: "×"
                                color: closeMa.containsMouse ? Theme.danger : Theme.textDim
                                font.family: Theme.fontFamily
                                font.pixelSize: 16
                            }

                            MouseArea {
                                id: closeMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.hide()
                            }
                        }
                    }

                    // Hairline bottom divider
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: Theme.border
                    }
                }

                // ---- Main Split Body (Categorized Sidebar + Page Content) ----
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0

                    // Left Categorized Sidebar
                    Rectangle {
                        Layout.preferredWidth: 204
                        Layout.fillHeight: true
                        color: Theme.alpha(Theme.bgPanel, 0.72)

                        Flickable {
                            id: sidebarFlick
                            anchors.fill: parent
                            anchors.topMargin: 10
                            anchors.bottomMargin: 12
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            contentWidth: width
                            contentHeight: navCol.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: navCol
                                width: sidebarFlick.width
                                spacing: 3

                                Repeater {
                                    model: root.filteredNavItems

                                    delegate: Column {
                                        id: navEntry
                                        required property var modelData
                                        required property int index
                                        readonly property bool isSelected: root.selectedIndex === modelData.origIndex

                                        width: navCol.width
                                        spacing: 3

                                        // Group heading
                                        Text {
                                            visible: navEntry.modelData.showGroup
                                            text: navEntry.modelData.group
                                            color: Theme.textFaint
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                            font.bold: true
                                            leftPadding: 10
                                            topPadding: navEntry.index === 0 ? 4 : 12
                                            bottomPadding: 3
                                        }

                                        // Nav pill
                                        Rectangle {
                                            width: parent.width
                                            height: 34
                                            radius: 8
                                            color: navEntry.isSelected
                                                ? Theme.alpha(Theme.accentSolid, 0.14)
                                                : (navMa.containsMouse ? Theme.alpha(Theme.text, 0.06) : "transparent")
                                            border.width: navEntry.isSelected ? 1 : 0
                                            border.color: Theme.alpha(Theme.accentSolid, 0.45)
                                            Behavior on color { ColorAnimation { duration: 100 } }

                                            // Left active accent bar
                                            Rectangle {
                                                visible: navEntry.isSelected
                                                width: 3
                                                height: 16
                                                radius: 2
                                                x: 4
                                                anchors.verticalCenter: parent.verticalCenter
                                                color: Theme.accentSolid
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 14
                                                anchors.rightMargin: 10
                                                spacing: 10

                                                Text {
                                                    text: navEntry.modelData.icon
                                                    font.family: Theme.iconFont
                                                    font.pixelSize: 14
                                                    Layout.preferredWidth: 18
                                                    horizontalAlignment: Text.AlignHCenter
                                                    color: navEntry.isSelected ? Theme.accentSolid : Theme.textDim
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: navEntry.modelData.name
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 12
                                                    font.bold: navEntry.isSelected
                                                    color: navEntry.isSelected ? Theme.text : Theme.textDim
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            MouseArea {
                                                id: navMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.selectedIndex = navEntry.modelData.origIndex
                                                    keyRoot.forceActiveFocus()
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Right hairline divider
                        Rectangle {
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            width: 1
                            color: Theme.border
                        }
                    }

                    // Right Content Stage
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        Loader {
                            id: pageLoader
                            anchors.fill: parent
                            anchors.leftMargin: 20
                            anchors.rightMargin: 16
                            anchors.topMargin: 14
                            anchors.bottomMargin: 14
                            active: win.visible
                            asynchronous: true
                            source: (win.visible && root.navItems[root.selectedIndex])
                                ? ("SettingsPages/" + root.navItems[root.selectedIndex].page + ".qml")
                                : ""

                            onLoaded: {
                                pageFade.restart()
                                if (!searchInput.activeFocus) keyRoot.forceActiveFocus()
                            }

                            SequentialAnimation {
                                id: pageFade
                                PropertyAction { target: pageLoader; property: "opacity"; value: 0 }
                                NumberAnimation {
                                    target: pageLoader
                                    property: "opacity"
                                    to: 1
                                    duration: 110
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }

                        Connections {
                            target: pageLoader.item
                            ignoreUnknownSignals: true
                            function onCloseRequested() { root.hide() }
                            function onSearchFocusReleased() { keyRoot.forceActiveFocus() }
                        }
                    }
                }
            }
        }
    }
}
